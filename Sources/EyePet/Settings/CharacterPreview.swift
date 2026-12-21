import SwiftUI

/// 선택한 캐릭터가 상태별로 어떻게 보이는지 실제 움직임 그대로 보여준다.
struct CharacterPreview: View {
    @ObservedObject var characters: CharacterStore
    @State private var expanded: PetPose?

    struct Sample {
        let pose: PetPose
        let label: String
        let mode: PetMode
        let exercise: ExerciseKind?
    }

    static let samples: [Sample] = [
        Sample(pose: .idle, label: "평소", mode: .idle, exercise: nil),
        Sample(pose: .alert, label: "알람", mode: .alerting, exercise: nil),
        Sample(pose: .exercise, label: "운동 중", mode: .exercising(step: 0, remaining: 0), exercise: .circle),
        Sample(pose: .closed, label: "눈 감기", mode: .exercising(step: 0, remaining: 0), exercise: .closed),
        Sample(pose: .done, label: "완료", mode: .celebrating, exercise: nil),
    ]

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(Self.samples, id: \.pose) { sample in
                    Button { expanded = sample.pose } label: {
                        VStack(spacing: 6) {
                            PetCharacter(
                                mode: sample.mode,
                                exercise: sample.exercise,
                                appearance: characters.appearance(for: sample.pose),
                                scale: 0.6
                            )
                            .frame(height: 90, alignment: .bottom)
                            Text(sample.label)
                                .font(.caption)
                            Text(fileLabel(sample.pose))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: Binding(
                        get: { expanded == sample.pose },
                        set: { if !$0 { expanded = nil } }
                    )) {
                        LargePreview(characters: characters, pose: sample.pose)
                    }
                }
            }
            Text("클릭하면 지금 크기(\(Int((characters.scale * 100).rounded()))%)로 크게 볼 수 있어요")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    /// 어떤 파일이 쓰이는지. 파일이 없으면 idle로 대체된다고 표시.
    private func fileLabel(_ pose: PetPose) -> String {
        guard let character = characters.selected else { return " " }
        if let url = character.files[pose] { return url.lastPathComponent }
        return "idle로 대체"
    }
}

/// 실제 펫 크기로 보는 미리보기. 안에서 상태와 운동 동작을 바꿔 볼 수 있다.
private struct LargePreview: View {
    @ObservedObject var characters: CharacterStore
    @State var pose: PetPose
    @State private var motion: ExerciseKind = .circle

    private var sample: CharacterPreview.Sample {
        CharacterPreview.samples.first { $0.pose == pose } ?? CharacterPreview.samples[0]
    }

    var body: some View {
        VStack(spacing: 12) {
            Picker("", selection: $pose) {
                ForEach(CharacterPreview.samples, id: \.pose) { Text($0.label).tag($0.pose) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if pose == .exercise {
                Picker("", selection: $motion) {
                    ForEach([ExerciseKind.leftRight, .upDown, .circleLeft, .circle, .farAway], id: \.self) { Text($0.shortTitle).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }

            PetCharacter(
                mode: sample.mode,
                exercise: pose == .exercise ? motion : sample.exercise,
                appearance: characters.appearance(for: pose),
                scale: characters.scale
            )
            .padding(.top, 30 * characters.scale)  // 튀어오르기·하트가 잘리지 않도록
            .padding(.horizontal, 30 * characters.scale)
            .padding(.bottom, 8)

            Text("실제 크기 \(Int((characters.scale * 100).rounded()))%")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(minWidth: 380)
    }
}

struct CharacterTile<Preview: View>: View {
    let name: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder var preview: Preview

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                preview
                    .frame(width: 64, height: 56)
                Text(name)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity)
            .padding(6)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Palette.body.opacity(0.15) : Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(isSelected ? Palette.body : Color.clear, lineWidth: 2)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}
