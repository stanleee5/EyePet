import SwiftUI

struct SpeechBubble<Content: View>: View {
    /// true면 꼬리가 위로 (말풍선이 펫 아래에 있을 때)
    var tailUp = false
    var tailOffset: CGFloat = 0
    @ViewBuilder var content: Content

    var body: some View {
        content
            .foregroundStyle(Palette.ink)
            .frame(width: PetLayout.bubbleWidth - 40)  // 좌우 패딩을 포함해 예약한 창 너비 안에 맞춘다
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .padding(tailUp ? .top : .bottom, BubbleShape.tail)
            .background(
                BubbleShape(tailOffset: tailOffset)
                    .fill(Color.white)
                    .scaleEffect(x: 1, y: tailUp ? -1 : 1)  // 꼬리를 위로 뒤집기
                    .shadow(color: .black.opacity(0.18), radius: 5, y: 2)
            )
            .padding(.horizontal, 8)
    }
}

struct BubbleShape: Shape {
    static let tail: CGFloat = 8
    var tailOffset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let r: CGFloat = 14
        let b = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height - Self.tail)
        let tailX = min(max(b.midX + tailOffset, b.minX + r + Self.tail), b.maxX - r - Self.tail)
        var p = Path()
        p.move(to: CGPoint(x: b.minX + r, y: b.minY))
        p.addLine(to: CGPoint(x: b.maxX - r, y: b.minY))
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.minY), tangent2End: CGPoint(x: b.maxX, y: b.minY + r), radius: r)
        p.addLine(to: CGPoint(x: b.maxX, y: b.maxY - r))
        p.addArc(tangent1End: CGPoint(x: b.maxX, y: b.maxY), tangent2End: CGPoint(x: b.maxX - r, y: b.maxY), radius: r)
        p.addLine(to: CGPoint(x: tailX + Self.tail, y: b.maxY))
        p.addLine(to: CGPoint(x: tailX, y: rect.maxY))
        p.addLine(to: CGPoint(x: tailX - Self.tail, y: b.maxY))
        p.addLine(to: CGPoint(x: b.minX + r, y: b.maxY))
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.maxY), tangent2End: CGPoint(x: b.minX, y: b.maxY - r), radius: r)
        p.addLine(to: CGPoint(x: b.minX, y: b.minY + r))
        p.addArc(tangent1End: CGPoint(x: b.minX, y: b.minY), tangent2End: CGPoint(x: b.minX + r, y: b.minY), radius: r)
        p.closeSubpath()
        return p
    }
}

struct PillButton: View {
    let title: String
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .foregroundStyle(primary ? Color.white : Palette.ink)
                .background(Capsule().fill(primary ? Palette.body : Color.black.opacity(0.07)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
