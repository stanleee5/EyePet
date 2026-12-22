import SwiftUI

struct RoutineSettings: View {
    @ObservedObject var state: PetState

    var body: some View {
        Form {
            Section {
                ForEach(Array(state.routine.enumerated()), id: \.element.id) { index, step in
                    HStack(spacing: 8) {
                        Toggle("", isOn: binding(step, \.enabled))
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
                                    .captionStyle()
                            }
                            Spacer()
                            NumberField(value: binding(step, \.seconds), range: PetState.stepSecondsRange, step: 5)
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
                    .captionStyle()
            }

            Section {
                HStack {
                    Button("기본값으로") { state.resetRoutine() }
                    Spacer()
                    Button("지금 해보기") { state.startExercise() }
                        .disabled(state.mode.isExercising)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func order(of step: ExerciseStep) -> Int? {
        guard step.enabled else { return nil }
        return state.routine.filter(\.enabled).firstIndex { $0.id == step.id }.map { $0 + 1 }
    }

    private func isLastEnabled(_ step: ExerciseStep) -> Bool {
        step.enabled && state.routine.filter(\.enabled).count == 1
    }

    // 다시 그려질 때 인덱스가 어긋나지 않도록 id로 찾아서 바인딩한다.
    private func binding<Value>(_ step: ExerciseStep, _ keyPath: WritableKeyPath<ExerciseStep, Value>) -> Binding<Value> {
        Binding(
            get: { (state.routine.first { $0.id == step.id } ?? step)[keyPath: keyPath] },
            set: { value in
                guard let i = state.routine.firstIndex(where: { $0.id == step.id }) else { return }
                state.routine[i][keyPath: keyPath] = value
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
