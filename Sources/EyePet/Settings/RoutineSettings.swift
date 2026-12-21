import SwiftUI

struct RoutineSettings: View {
    @ObservedObject var state: PetState

    var body: some View {
        Form {
            Section {
                ForEach(Array(state.routine.enumerated()), id: \.element.id) { index, step in
                    HStack(spacing: 8) {
                        Toggle("", isOn: enabledBinding(step.id))
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            .disabled(isLastEnabled(step))
                        Group {
                            Text(order(of: step).map { "\($0)" } ?? "–")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                                .frame(width: 16)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(step.kind.title)
                                Text(step.kind.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            NumberField(value: secondsBinding(step.id), range: PetState.stepSecondsRange, step: 5)
                            Text("초")
                        }
                        .opacity(step.enabled ? 1 : 0.4)
                        Button { move(step.id, by: -1) } label: { Image(systemName: "chevron.up") }
                            .disabled(index == 0)
                        Button { move(step.id, by: 1) } label: { Image(systemName: "chevron.down") }
                            .disabled(index == state.routine.count - 1)
                    }
                    .buttonStyle(.borderless)
                }
            } header: {
                Text("순서와 시간")
            } footer: {
                Text("체크한 단계만 위에서부터 순서대로 진행해요. 총 \(formatSeconds(state.routineSeconds)) · 단계마다 \(PetState.stepSecondsRange.lowerBound)~\(PetState.stepSecondsRange.upperBound)초")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                HStack {
                    Button("기본값으로") { state.resetRoutine() }
                    Spacer()
                    Button("지금 해보기") { state.startExercise() }
                        .disabled(isExercising)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var isExercising: Bool {
        if case .exercising = state.mode { return true }
        return false
    }

    /// 켜진 단계 중 몇 번째인지 (꺼진 단계는 nil)
    private func order(of step: ExerciseStep) -> Int? {
        guard step.enabled else { return nil }
        return state.routine.filter(\.enabled).firstIndex { $0.id == step.id }.map { $0 + 1 }
    }

    /// 마지막 남은 켜진 단계는 끌 수 없다.
    private func isLastEnabled(_ step: ExerciseStep) -> Bool {
        step.enabled && state.routine.filter(\.enabled).count == 1
    }

    // 다시 그려질 때 인덱스가 어긋나지 않도록 id로 찾아서 바인딩한다.
    private func enabledBinding(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { state.routine.first { $0.id == id }?.enabled ?? false },
            set: { enabled in
                if let i = state.routine.firstIndex(where: { $0.id == id }) { state.routine[i].enabled = enabled }
            }
        )
    }

    private func secondsBinding(_ id: UUID) -> Binding<Int> {
        Binding(
            get: { state.routine.first { $0.id == id }?.seconds ?? 10 },
            set: { seconds in
                if let i = state.routine.firstIndex(where: { $0.id == id }) { state.routine[i].seconds = seconds }
            }
        )
    }

    private func move(_ id: UUID, by offset: Int) {
        guard let i = state.routine.firstIndex(where: { $0.id == id }) else { return }
        let j = i + offset
        guard state.routine.indices.contains(j) else { return }
        state.routine.swapAt(i, j)
    }
}
