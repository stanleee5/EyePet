import SwiftUI

struct ExerciseGuide: View {
    let kind: ExerciseKind

    var body: some View {
        switch kind {
        case .leftRight, .upDown, .circleLeft, .circle:
            TimelineView(.periodic(from: PetCharacter.clockOrigin, by: PetCharacter.refreshInterval)) { context in
                let t = context.date.timeIntervalSinceReferenceDate
                ZStack {
                    track
                    Circle()
                        .fill(Palette.body)
                        .frame(width: 10, height: 10)
                        .offset(dotOffset(t: t))
                }
            }
            .frame(width: 64, height: kind == .leftRight ? 14 : 40)
        case .farAway, .closed:
            EmptyView()
        }
    }

    @ViewBuilder private var track: some View {
        let stroke = Palette.ink.opacity(0.15)
        switch kind {
        case .leftRight: Capsule().stroke(stroke, lineWidth: 2).frame(width: 64, height: 14)
        case .upDown: Capsule().stroke(stroke, lineWidth: 2).frame(width: 14, height: 40)
        default: Circle().stroke(stroke, lineWidth: 2).frame(width: 40, height: 40)
        }
    }

    /// PetCharacter의 눈동자와 같은 속도로 움직인다.
    private func dotOffset(t: Double) -> CGSize {
        let g = kind.gaze(at: t) ?? .zero
        switch kind {
        case .leftRight: return CGSize(width: g.width * 25, height: 0)
        case .upDown: return CGSize(width: 0, height: g.height * 13)
        default: return CGSize(width: g.width * 15, height: g.height * 15)
        }
    }
}
