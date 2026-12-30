import AppKit
import Testing
@testable import EyePet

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
        var elapsed = 0.0
        let state = PetState(defaults: defaultsWithCompletions(), now: { now }, uptime: { elapsed })
        state.startExercise()
        elapsed += 1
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
        var elapsed = 0.0
        let state = PetState(defaults: defaults, now: { now }, uptime: { elapsed })
        state.routine = [ExerciseStep(kind: .closed, seconds: 5)]
        state.startExercise()
        elapsed += 5
        state.tick()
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

    @Test func delayedTicksPreserveDeadlinesAndRoutineSnapshot() {
        var elapsed = 100.0
        let state = PetState(defaults: MemoryDefaults(), uptime: { elapsed })
        state.startExercise()
        state.routine = [ExerciseStep(kind: .closed, seconds: 15)]
        elapsed += 12.25
        state.tick()
        state.tick()
        #expect(state.mode == .exercising(step: 2, remaining: 3))
        elapsed += 27.75
        state.tick()
        #expect(state.mode == .awaitingConfirm)
        state.startExercise()
        #expect(state.mode == .exercising(step: 0, remaining: 15))
        #expect(state.currentExercise == .closed)
    }

    @Test func sleepAndWallClockChangesDoNotAdvanceExercise() {
        var wall = date(20)
        var uptime = 0.0
        let state = PetState(defaults: MemoryDefaults(), now: { wall }, uptime: { uptime })
        state.startExercise()
        state.handleSleep()
        wall += 3600
        state.tick()
        state.handleWake()
        uptime += 1.2
        state.tick()
        #expect(state.mode == .exercising(step: 0, remaining: 4))
    }

    @Test func restoredSettingsRespectLimitsAndLegacyRoutine() {
        let defaults = MemoryDefaults()
        defaults.set(Int.max, forKey: "intervalMinutes")
        defaults.set(300, forKey: "snoozeMinutes")
        defaults.set(Data(#"[{"kind":"circle","seconds":1}]"#.utf8), forKey: "routine")
        let state = PetState(defaults: defaults)
        #expect(state.intervalMinutes == 720)
        #expect(state.snoozeMinutes == 60)
        #expect(state.routine.filter(\.enabled).map(\.kind) == [.circleLeft, .circle])
        #expect(state.routineSeconds == 10)
    }

    @Test func idleTimerSchedulesOnDemandInsteadOfPollingEverySecond() throws {
        var now = date(20)
        var elapsed = 0.0
        let state = PetState(defaults: MemoryDefaults(), now: { now }, uptime: { elapsed })
        let idleFire = try #require(state.nextTimerFireDate)
        #expect(idleFire.timeIntervalSinceNow > 3500)

        state.handleSleep()
        #expect(state.nextTimerFireDate == nil)
        now += 600
        state.handleWake()
        #expect(try #require(state.nextTimerFireDate).timeIntervalSinceNow > 3500)

        state.routine = [ExerciseStep(kind: .closed, seconds: 5)]
        state.startExercise()
        let exerciseFire = try #require(state.nextTimerFireDate)
        #expect(exerciseFire.timeIntervalSinceNow <= 2)

        elapsed += 5
        state.tick()
        #expect(state.mode == .awaitingConfirm)
        #expect(state.nextTimerFireDate == nil)

        state.confirmDone()
        #expect(state.mode == .celebrating)
        #expect(state.nextTimerFireDate == nil)
    }

    @Test func backwardClockJumpDuringAlertingKeepsNagIntervalBounded() throws {
        var now = date(20, hour: 15)
        let state = PetState(defaults: MemoryDefaults(), now: { now })
        now += 60 * 60
        state.tick()
        #expect(state.mode == .alerting)

        now -= 60 * 60
        state.tick()
        let fire = try #require(state.nextTimerFireDate)
        #expect(fire.timeIntervalSinceNow <= PetState.nagInterval + 2)
    }
}
