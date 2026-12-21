import SwiftUI

struct PetView: View {
    @ObservedObject var state: PetState
    @ObservedObject var characters: CharacterStore
    @ObservedObject var placement: PetPlacement
    /// 펫을 드래그하는 중이면 false, 끝나면 true
    var onDrag: (Bool) -> Void
    var onOpenSettings: () -> Void
    var onHide: () -> Void
    var onQuit: () -> Void

    @State private var hovering = false

    var body: some View {
        let below = placement.bubbleBelow
        VStack(spacing: 2) {
            if !below { bubble }
            PetCharacter(
                mode: state.mode,
                exercise: state.currentExercise,
                appearance: characters.appearance(for: PetPose.pose(for: state.mode, exercise: state.currentExercise)),
                scale: characters.scale
            )
                .onHover { hovering = $0 }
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
        // 창 크기와 상관없이 펫을 창 끝(말풍선 반대쪽)에 붙인다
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
                .monospacedDigit()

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
                    ExerciseGuide(kind: step.kind)  // 이미지 캐릭터는 눈으로 시범을 못 보이니 대신 표시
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
