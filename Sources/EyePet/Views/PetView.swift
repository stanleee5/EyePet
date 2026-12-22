import SwiftUI

struct PetView: View {
    @ObservedObject var state: PetState
    @ObservedObject var characters: CharacterStore
    @ObservedObject var placement: PetPlacement
    var onDrag: (_ ended: Bool) -> Void
    var onOpenSettings: () -> Void
    var onHide: () -> Void
    var onQuit: () -> Void

    @State private var hovering = false
    @State private var cursorGaze = CursorGaze()

    var body: some View {
        if placement.isVisible {
            content
        }
    }

    private var content: some View {
        let below = placement.bubbleBelow
        let pose = PetPose.pose(for: state.mode, exercise: state.currentExercise)
        let appearance = characters.appearance(for: pose)
        return VStack(spacing: 2) {
            if !below { bubble }
            PetCharacter(
                mode: state.mode,
                exercise: state.currentExercise,
                appearance: appearance,
                scale: characters.scale, cursorGaze: appearance.motion.cursorCenterY == nil ? nil : cursorGaze
            )
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let point):
                        if !hovering { hovering = true }
                        guard let centerY = appearance.motion.cursorCenterY else { return }
                        let x = (point.x / characters.scale - 45) / 40
                        let y = (point.y / characters.scale - centerY) / 36
                        let length = max(1, hypot(x, y))
                        cursorGaze.value = CGSize(width: x / length, height: y / length)
                    case .ended:
                        hovering = false
                        cursorGaze.value = nil
                    }
                }
                .gesture(
                    DragGesture(minimumDistance: 2)
                        .onChanged { _ in onDrag(false) }
                        .onEnded { _ in onDrag(true) }
                )
                .contextMenu {
                    Button("지금 눈 운동하기") { state.startExercise() }
                    Button("캐릭터 셔플") { characters.shuffle() }
                    Button("눈 셔플") { characters.shuffleEyes() }
                    Button("설정…", action: onOpenSettings)
                    Button("펫 숨기기", action: onHide)
                    Divider()
                    Button("종료", action: onQuit)
                }
                .offset(x: placement.petOffsetX)
            if below { bubble }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: below ? .top : .bottom)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: state.mode)
        .animation(.easeOut(duration: 0.15), value: hovering)
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private var bubble: some View {
        if state.mode != .idle || hovering {
            SpeechBubble(tailUp: placement.bubbleBelow, tailOffset: placement.petOffsetX) { bubbleContent }
                .transition(.scale(scale: 0.85, anchor: placement.bubbleBelow ? .top : .bottom).combined(with: .opacity))
        }
    }

    @ViewBuilder private var bubbleContent: some View {
        switch state.mode {
        case .idle:
            Text("다음 눈 운동까지 \(formatCountdown(state.secondsUntilAlarm))")
                .font(.system(size: 12, weight: .medium))

        case .alerting:
            VStack(spacing: 8) {
                Text("눈 운동 할 시간이야! 👀")
                    .font(.system(size: 14, weight: .bold))
                Text("\(formatSeconds(state.routineSeconds))이면 충분해")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    PillButton(title: "시작하기", primary: true) { state.startExercise() }
                    PillButton(title: "\(state.snoozeMinutes)분 뒤에") { state.snooze() }
                }
            }

        case .exercising(let index, let remaining):
            let step = state.activeRoutine[index]
            VStack(spacing: 3) {
                Text("\(index + 1)/\(state.activeRoutine.count) · \(step.kind.title)")
                    .font(.system(size: 13, weight: .bold))
                Text(step.kind.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if characters.selected != nil {
                    ExerciseGuide(kind: step.kind)
                }
                Text("\(remaining)")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Palette.body)
                Text(step.kind == .farAway || step.kind == .closed ? "화면 말고 다른 곳을 봐요" : "내 눈을 따라 해봐!")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

        case .awaitingConfirm:
            VStack(spacing: 8) {
                Text("수고했어! 다 따라 했지?")
                    .font(.system(size: 14, weight: .bold))
                HStack(spacing: 6) {
                    PillButton(title: "다 했어요 ✓", primary: true) { state.confirmDone() }
                    PillButton(title: "한 번 더") { state.startExercise() }
                }
            }

        case .celebrating:
            VStack(spacing: 3) {
                Text("최고야! 💛")
                    .font(.system(size: 14, weight: .bold))
                Text("오늘 \(state.completedToday)번째 · 다음은 \(formatMinutes(state.intervalMinutes)) 뒤")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }
}
