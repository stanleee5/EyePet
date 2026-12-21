import AppKit
import Testing
@testable import EyePet

/// 실제 앱의 사용자 설정을 건드리지 않는 저장소.
private final class MemoryDefaults: UserDefaults {
    private var values: [String: Any] = [:]

    override func set(_ value: Any?, forKey key: String) { values[key] = value }
    override func integer(forKey key: String) -> Int { values[key] as? Int ?? 0 }
    override func string(forKey key: String) -> String? { values[key] as? String }
    override func data(forKey key: String) -> Data? { values[key] as? Data }
}

@MainActor
struct PetStateTests {
    private func date(_ day: Int, hour: Int = 12) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: day, hour: hour))!
    }

    private func defaultsWithCompletions() -> UserDefaults {
        let defaults = MemoryDefaults()
        defaults.set("2026-10-20", forKey: "completedDay")
        defaults.set(3, forKey: "completedCount")
        return defaults
    }

    @Test func testStartingExerciseRequestsVisibilityAfterPreparingRoutine() {
        let state = PetState(defaults: MemoryDefaults(), now: { self.date(20) })
        state.routine = [ExerciseStep(kind: .closed, seconds: 5)]
        var shown = false
        state.onExerciseStarted = { [unowned state] in
            #expect(state.mode == .exercising(step: 0, remaining: 5))
            #expect(state.currentExercise == .closed)
            shown = true
        }

        state.startExercise()
        #expect(shown)
        shown = false
        state.startExercise()
        #expect(shown, "다시 시작할 때도 숨겨진 안내를 표시해야 한다")
    }

    @Test func testNextDayResetsCountOnTickWithoutCompletingExercise() {
        var now = date(20)
        let state = PetState(defaults: defaultsWithCompletions(), now: { now })
        state.tick()
        #expect(state.completedToday == 3)

        now = date(21)
        state.tick()
        #expect(state.completedToday == 0)
        state.tick()
        #expect(state.completedToday == 0)
    }

    @Test func testMidnightDuringExerciseResetsCountAndKeepsProgress() {
        var now = date(20)
        let state = PetState(defaults: defaultsWithCompletions(), now: { now })
        state.startExercise()
        now = date(21)
        state.tick()

        #expect(state.completedToday == 0)
        #expect(state.mode == .exercising(step: 0, remaining: 4))
    }

    @Test func testWakeResetsCountAndPausesAlarmWhileAsleep() {
        var now = date(20)
        let state = PetState(defaults: defaultsWithCompletions(), now: { now })
        let alarm = state.nextAlarm
        state.handleSleep()
        now = date(21)
        state.handleWake()

        #expect(state.completedToday == 0)
        #expect(state.mode == .idle)
        #expect(state.nextAlarm == alarm.addingTimeInterval(24 * 60 * 60))
    }

    @Test func testWakeDuringExerciseRefreshesCountBeforeEarlyReturn() {
        var now = date(20)
        let state = PetState(defaults: defaultsWithCompletions(), now: { now })
        state.startExercise()
        let mode = state.mode
        now = date(21)
        state.handleWake()

        #expect(state.completedToday == 0)
        #expect(state.mode == mode)
    }

    @Test func testFirstCompletionOnNewDayCountsOneAndRestartsAlarm() {
        var now = date(20)
        let defaults = defaultsWithCompletions()
        let state = PetState(defaults: defaults, now: { now })
        state.routine = [ExerciseStep(kind: .closed, seconds: 5)]
        state.startExercise()
        for _ in 0..<5 { state.tick() }
        #expect(state.mode == .awaitingConfirm)

        now = date(21)
        state.tick()
        #expect(state.completedToday == 0)
        state.confirmDone()

        #expect(state.completedToday == 1)
        #expect(defaults.integer(forKey: "completedCount") == 1)
        #expect(defaults.string(forKey: "completedDay") == "2026-10-21")
        #expect(state.nextAlarm == now.addingTimeInterval(60 * 60))
        #expect(state.mode == .celebrating)
    }

    @Test func testLidCloseDelaysAlarmBySleepTime() {
        var now = date(20)
        let state = PetState(defaults: MemoryDefaults(), now: { now })
        let alarm = state.nextAlarm
        state.handleSleep()
        now += 3 * 60 * 60  // 알람 시각을 넘겨서 잠듦
        state.tick()        // 깨어난 직후 handleWake보다 먼저 불려도
        #expect(state.mode == .idle, "덮개를 닫은 동안은 알람이 울리지 않는다")
        state.handleWake()

        #expect(state.nextAlarm == alarm.addingTimeInterval(3 * 60 * 60), "닫아 둔 시간만큼 알람을 미룬다")
        #expect(state.secondsUntilAlarm == 60 * 60)
    }

    @Test func testWakeWithoutSleepKeepsAlarm() {
        var now = date(20)
        let state = PetState(defaults: MemoryDefaults(), now: { now })
        let alarm = state.nextAlarm
        now += 60
        state.handleWake()
        #expect(state.nextAlarm == alarm)
    }
}
