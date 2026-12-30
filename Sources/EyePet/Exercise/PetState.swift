import AppKit

final class PetState: ObservableObject {
    static var defaultRoutine: [ExerciseStep] {
        [
            ExerciseStep(kind: .leftRight, seconds: 5),
            ExerciseStep(kind: .upDown, seconds: 5),
            ExerciseStep(kind: .circleLeft, seconds: 5),
            ExerciseStep(kind: .circle, seconds: 5),
            ExerciseStep(kind: .farAway, seconds: 10),
            ExerciseStep(kind: .closed, seconds: 10),
        ]
    }
    static let intervalPresets = [60, 120, 180]
    static let defaultInterval = 60
    static let intervalRange = 1...720
    static let stepSecondsRange = 5...300
    static let snoozeRange = 1...60
    static let nagInterval: TimeInterval = 60

    private enum Keys {
        static let interval = "intervalMinutes"
        static let snooze = "snoozeMinutes"
        static let routine = "routine"
        static let completedCount = "completedCount"
        static let completedDay = "completedDay"
    }

    @Published private(set) var mode: PetMode = .idle
    @Published private(set) var nextAlarm: Date
    @Published private(set) var completedToday: Int
    @Published var intervalMinutes: Int {
        didSet {
            // @Published 프로퍼티는 didSet 안에서 다시 대입하면 didSet이 또 불리므로, 범위를 벗어났을 때만 대입한다.
            let clamped = intervalMinutes.clamped(to: Self.intervalRange)
            guard clamped == intervalMinutes else { intervalMinutes = clamped; return }
            guard intervalMinutes != oldValue else { return }
            defaults.set(intervalMinutes, forKey: Keys.interval)
            if mode == .idle { scheduleNext(after: intervalMinutes) }
        }
    }
    @Published var snoozeMinutes: Int {
        didSet {
            let clamped = snoozeMinutes.clamped(to: Self.snoozeRange)
            guard clamped == snoozeMinutes else { snoozeMinutes = clamped; return }
            defaults.set(snoozeMinutes, forKey: Keys.snooze)
        }
    }

    /// 눈 운동 순서와 단계별 시간. 모든 종류가 한 번씩 들어 있고, 최소 한 단계는 켜져 있다.
    @Published var routine: [ExerciseStep] {
        didSet {
            let sanitized = Self.sanitize(routine)
            guard sanitized == routine else { routine = sanitized; return }
            defaults.set(try? JSONEncoder().encode(routine), forKey: Keys.routine)
        }
    }
    /// 진행 중인 운동은 시작할 때의 순서를 그대로 쓴다 (도중에 설정을 바꿔도 안전하도록).
    @Published private(set) var activeRoutine: [ExerciseStep] = []

    var onAlert: (() -> Void)?
    var onExerciseStarted: (() -> Void)?
    var onCompleted: (() -> Void)?

    // 잠자기와 시스템 시각 변경의 영향을 받지 않는 운동용 시계.
    private let uptime: () -> TimeInterval
    private var stepDeadline: TimeInterval = 0
    private var ticker: Timer?
    private var celebrationWorkItem: DispatchWorkItem?
    private var observers: [NSObjectProtocol] = []
    private var lastNag = Date.distantPast
    private let defaults: UserDefaults
    private let now: () -> Date
    private var sleptAt: Date?
    var nextTimerFireDate: Date? { ticker?.fireDate }

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init,
         uptime: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.uptime = uptime
        self.defaults = defaults
        self.now = now
        let saved = defaults.integer(forKey: Keys.interval)
        let interval = saved > 0 ? saved.clamped(to: Self.intervalRange) : Self.defaultInterval
        intervalMinutes = interval
        let savedSnooze = defaults.integer(forKey: Keys.snooze)
        snoozeMinutes = savedSnooze > 0 ? savedSnooze.clamped(to: Self.snoozeRange) : 5
        routine = defaults.data(forKey: Keys.routine)
            .flatMap { try? JSONDecoder().decode([ExerciseStep].self, from: $0) }
            .map(Self.sanitize) ?? Self.defaultRoutine
        nextAlarm = now().addingTimeInterval(TimeInterval(interval * 60))
        completedToday = Self.completedCount(in: defaults, on: now())

        observers = [
            NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
                self?.refreshCompletedToday()
            },
            NotificationCenter.default.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
                self?.tick()
            },
        ]
        scheduleTimer()
    }

    deinit {
        ticker?.invalidate()
        celebrationWorkItem?.cancel()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
    }

    var secondsUntilAlarm: Int {
        secondsUntilAlarm(at: now())
    }

    func secondsUntilAlarm(at date: Date) -> Int {
        max(0, Int(nextAlarm.timeIntervalSince(date).rounded(.up)))
    }

    var currentExercise: ExerciseKind? {
        if case .exercising(let index, _) = mode { return activeRoutine[index].kind }
        return nil
    }

    var routineSeconds: Int {
        routine.filter(\.enabled).reduce(0) { $0 + $1.seconds }
    }

    private static func sanitize(_ steps: [ExerciseStep]) -> [ExerciseStep] {
        var seen = Set<ExerciseKind>()
        var result = steps.filter { seen.insert($0.kind).inserted }
        for i in result.indices {
            result[i].seconds = result[i].seconds.clamped(to: stepSecondsRange)
        }
        // 예전 설정에는 왼쪽 방향 굴리기가 없으므로 오른쪽 방향 바로 앞에 같은 켜짐 상태로 넣는다
        if !seen.contains(.circleLeft), let i = result.firstIndex(where: { $0.kind == .circle }) {
            result.insert(ExerciseStep(kind: .circleLeft, seconds: 5, enabled: result[i].enabled), at: i)
            seen.insert(.circleLeft)
        }
        for kind in ExerciseKind.allCases where !seen.contains(kind) {
            let seconds = defaultRoutine.first { $0.kind == kind }?.seconds ?? 10
            result.append(ExerciseStep(kind: kind, seconds: seconds, enabled: false))
        }
        if !result.contains(where: \.enabled) { result[0].enabled = true }
        return result
    }

    func resetRoutine() {
        routine = Self.defaultRoutine
    }

    // MARK: - Actions

    func startExercise() {
        cancelCelebration()
        activeRoutine = routine.filter(\.enabled)
        stepDeadline = uptime() + TimeInterval(activeRoutine[0].seconds)
        mode = .exercising(step: 0, remaining: activeRoutine[0].seconds)
        scheduleTimer()
        onExerciseStarted?()
    }

    func snooze() {
        cancelCelebration()
        mode = .idle
        scheduleNext(after: snoozeMinutes)
    }

    func confirmDone() {
        guard mode == .awaitingConfirm else { return }
        recordCompletion()
        mode = .celebrating
        scheduleNext(after: intervalMinutes)
        cancelCelebration()
        let item = DispatchWorkItem { [weak self] in
            guard let self, self.mode == .celebrating else { return }
            self.celebrationWorkItem = nil
            self.mode = .idle
            self.scheduleTimer()
            self.onCompleted?()
        }
        celebrationWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: item)
    }

    private func cancelCelebration() {
        celebrationWorkItem?.cancel()
        celebrationWorkItem = nil
    }

    func handleSleep() {
        if sleptAt == nil {
            sleptAt = now()
            scheduleTimer()
        }
    }

    /// 깨어나면 잠든 시간만큼 알람을 미룬다 (덮개를 닫은 동안은 타이머가 멈춘 것으로).
    func handleWake() {
        refreshCompletedToday()
        guard let sleptAt else { return }
        self.sleptAt = nil
        if mode == .idle || mode == .celebrating {
            nextAlarm = nextAlarm.addingTimeInterval(max(0, now().timeIntervalSince(sleptAt)))
        }
        scheduleTimer()
    }

    // MARK: - Timer

    func tick() {
        refreshCompletedToday()
        guard sleptAt == nil else { return }
        switch mode {
        case .idle:
            if now() >= nextAlarm {
                mode = .alerting
                nag()
            }
            scheduleTimer()
        case .alerting:
            if now().timeIntervalSince(lastNag) >= Self.nagInterval { nag() }
            scheduleTimer()
        case .exercising(let index, _):
            advanceExercise(from: index)
        case .awaitingConfirm, .celebrating:
            break
        }
    }

    private func scheduleTimer() {
        ticker?.invalidate()
        ticker = nil
        guard sleptAt == nil else { return }
        let timer: Timer
        switch mode {
        case .idle:
            timer = makeOneShotTimer(delay: max(0.05, nextAlarm.timeIntervalSince(now())))
        case .alerting:
            let current = now()
            if lastNag > current { lastNag = current }
            timer = makeOneShotTimer(delay: max(0.05, Self.nagInterval - current.timeIntervalSince(lastNag)))
        case .exercising:
            timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
            timer.tolerance = 0.05
        case .awaitingConfirm, .celebrating:
            return
        }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    private func makeOneShotTimer(delay: TimeInterval) -> Timer {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in self?.tick() }
        timer.tolerance = min(0.5, delay * 0.05)
        return timer
    }

    // 지연된 tick은 이전 단계의 마감 시각을 기준으로 따라잡고 소리는 한 번만 낸다.
    private func advanceExercise(from index: Int) {
        let current = uptime()
        var step = index
        while current >= stepDeadline {
            step += 1
            guard step < activeRoutine.count else {
                mode = .awaitingConfirm
                scheduleTimer()
                NSSound(named: "Glass")?.play()
                return
            }
            stepDeadline += TimeInterval(activeRoutine[step].seconds)
        }
        if step != index { NSSound(named: "Tink")?.play() }
        let remaining = Int(ceil(stepDeadline - current))
        let updated = PetMode.exercising(step: step, remaining: remaining)
        if mode != updated { mode = updated }
    }

    private func nag() {
        lastNag = now()
        NSSound(named: "Ping")?.play()
        onAlert?()
    }

    private func scheduleNext(after minutes: Int) {
        nextAlarm = now().addingTimeInterval(TimeInterval(minutes * 60))
        scheduleTimer()
    }

    func refreshCompletedToday() {
        let count = Self.completedCount(in: defaults, on: now())
        if completedToday != count { completedToday = count }
    }

    private func recordCompletion() {
        let date = now()
        completedToday = Self.completedCount(in: defaults, on: date) + 1
        defaults.set(Self.todayKey(at: date), forKey: Keys.completedDay)
        defaults.set(completedToday, forKey: Keys.completedCount)
    }

    private static func completedCount(in defaults: UserDefaults, on date: Date) -> Int {
        defaults.string(forKey: Keys.completedDay) == todayKey(at: date) ? defaults.integer(forKey: Keys.completedCount) : 0
    }

    private static func todayKey(at date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
}
