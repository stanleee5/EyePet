import AppKit

/// 알람 타이머와 눈 운동 진행 상태를 관리한다.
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
    /// 확인하지 않으면 이 간격(초)마다 다시 소리로 알린다.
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
            if mode == .idle { scheduleNext() }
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

    /// 알람이 울릴 때마다 호출된다 (숨겨진 펫을 다시 띄우는 용도).
    var onAlert: (() -> Void)?
    /// 설정·메뉴바 등 어느 경로에서 시작하든 운동 안내를 표시한다.
    var onExerciseStarted: (() -> Void)?
    /// 운동을 마치고 축하 애니메이션까지 끝났을 때
    var onCompleted: (() -> Void)?

    // 잠자기와 시스템 시각 변경의 영향을 받지 않는 운동용 시계.
    private let uptime: () -> TimeInterval
    private var stepDeadline: TimeInterval = 0
    private var ticker: Timer?
    private var lastNag = Date.distantPast
    private let defaults: UserDefaults
    private let now: () -> Date
    /// 덮개를 닫아 잠든 때. 깨어날 때까지 알람 타이머를 멈춘다.
    private var sleptAt: Date?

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
        completedToday = defaults.string(forKey: Keys.completedDay) == Self.todayKey(at: now())
            ? defaults.integer(forKey: Keys.completedCount) : 0

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        ticker = timer
    }

    deinit {
        ticker?.invalidate()
    }

    var secondsUntilAlarm: Int {
        max(0, Int(nextAlarm.timeIntervalSince(now()).rounded(.up)))
    }

    var currentExercise: ExerciseKind? {
        if case .exercising(let index, _) = mode { return activeRoutine[index].kind }
        return nil
    }

    /// 켜진 단계만 더한 총 시간
    var routineSeconds: Int {
        routine.filter(\.enabled).reduce(0) { $0 + $1.seconds }
    }

    private static func sanitize(_ steps: [ExerciseStep]) -> [ExerciseStep] {
        var seen = Set<ExerciseKind>()
        var result = steps.filter { seen.insert($0.kind).inserted }  // 종류마다 하나씩만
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
        activeRoutine = routine.filter(\.enabled)
        stepDeadline = uptime() + TimeInterval(activeRoutine[0].seconds)
        mode = .exercising(step: 0, remaining: activeRoutine[0].seconds)
        onExerciseStarted?()
    }

    func snooze() {
        mode = .idle
        nextAlarm = now().addingTimeInterval(TimeInterval(snoozeMinutes * 60))
    }

    /// 운동을 끝까지 마친 뒤에만 호출할 수 있다 (awaitingConfirm 상태에서만 버튼이 보임).
    func confirmDone() {
        guard mode == .awaitingConfirm else { return }
        recordCompletion()
        scheduleNext()
        mode = .celebrating
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.mode == .celebrating else { return }
            self.mode = .idle
            self.onCompleted?()
        }
    }

    /// 맥북 덮개를 닫아 잠들 때
    func handleSleep() {
        if sleptAt == nil { sleptAt = now() }
    }

    /// 깨어나면 잠든 시간만큼 알람을 미룬다 (덮개를 닫은 동안은 타이머가 멈춘 것으로).
    func handleWake() {
        refreshCompletedToday()
        guard let sleptAt else { return }
        self.sleptAt = nil
        if mode == .idle || mode == .celebrating {
            nextAlarm = nextAlarm.addingTimeInterval(now().timeIntervalSince(sleptAt))
        }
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
            } else {
                objectWillChange.send()  // 남은 시간 표시 갱신
            }
        case .alerting:
            if now().timeIntervalSince(lastNag) >= Self.nagInterval { nag() }
        case .exercising(let index, _):
            advanceExercise(from: index)
        case .awaitingConfirm, .celebrating:
            break
        }
    }

    // 지연된 tick은 이전 단계의 마감 시각을 기준으로 따라잡고 소리는 한 번만 낸다.
    private func advanceExercise(from index: Int) {
        let current = uptime()
        var step = index
        while current >= stepDeadline {
            step += 1
            guard step < activeRoutine.count else {
                mode = .awaitingConfirm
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

    private func scheduleNext() {
        nextAlarm = now().addingTimeInterval(TimeInterval(intervalMinutes * 60))
    }

    private func refreshCompletedToday() {
        let count = defaults.string(forKey: Keys.completedDay) == Self.todayKey(at: now())
            ? defaults.integer(forKey: Keys.completedCount) : 0
        if completedToday != count { completedToday = count }
    }

    private func recordCompletion() {
        let today = Self.todayKey(at: now())
        let base = defaults.string(forKey: Keys.completedDay) == today ? defaults.integer(forKey: Keys.completedCount) : 0
        completedToday = base + 1
        defaults.set(today, forKey: Keys.completedDay)
        defaults.set(completedToday, forKey: Keys.completedCount)
    }

    private static func todayKey(at date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year!)-\(c.month!)-\(c.day!)"
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
