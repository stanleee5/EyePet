import SwiftUI

struct Eye: View {
    let look: CGSize
    let closed: Bool
    let happy: Bool
    let pupilScale: CGFloat
    /// 사용자가 고른 눈 색("#RRGGBB") 또는 특이한 눈
    var style: String? = nil

    var body: some View {
        ZStack {
            if happy {
                ArcLine(bulgeUp: true)
                    .stroke(Palette.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 16, height: 7)
            } else if closed {
                ArcLine(bulgeUp: false)
                    .stroke(Palette.ink, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 16, height: 6)
            } else {
                Ellipse().fill(Color.white).frame(width: 22, height: 24)
                Group {
                    if let special = style.flatMap(SpecialEye.init) {
                        SpecialPupil(style: special, radius: 7 * pupilScale)
                    } else {
                        Circle()
                            .fill(style.map { Color(hex: $0) } ?? Palette.ink)
                            .frame(width: 11 * pupilScale, height: 11 * pupilScale)
                            .overlay(Circle().fill(Color.white).frame(width: 3.5, height: 3.5).offset(x: 2, y: -2))
                    }
                }
                .offset(x: look.width * 5, y: look.height * 6)
            }
        }
        .frame(width: 22, height: 24)
    }
}

/// 무지개·별·하트 같은 특이한 눈. radius는 홍채(없으면 눈동자) 반지름.
struct SpecialPupil: View {
    let style: SpecialEye
    let radius: CGFloat

    var body: some View {
        let r = radius
        ZStack {
            switch style {
            case .rainbow:
                Circle().fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                Circle().fill(Color.black).frame(width: r * 0.8, height: r * 0.8)
                shine(r)
            case .star:
                StarShape().fill(Color(hex: "#FFD54F")).overlay(StarShape().stroke(Color(hex: "#F57F17"), lineWidth: max(1, r * 0.1)))
                    .frame(width: r * 2.2, height: r * 2.2)
                Circle().fill(Color.white.opacity(0.9)).frame(width: r * 0.4, height: r * 0.4).offset(x: -r * 0.2, y: -r * 0.15)
            case .heart:
                HeartShape().fill(LinearGradient(colors: [Color(hex: "#FF6FA8"), Color(hex: "#D81B60")], startPoint: .top, endPoint: .bottom))
                    .frame(width: r * 2.1, height: r * 2)
                Circle().fill(Color.white.opacity(0.9)).frame(width: r * 0.45, height: r * 0.45).offset(x: -r * 0.4, y: -r * 0.4)
            case .cat:
                Circle().fill(RadialGradient(colors: [Color(hex: "#F7E35A"), Color(hex: "#9CCC3C"), Color(hex: "#4E7A1E")],
                                             center: .center, startRadius: 0, endRadius: r))
                Capsule().fill(Color.black).frame(width: r * 0.28, height: r * 1.7)
                shine(r)
            case .galaxy:
                Circle().fill(RadialGradient(colors: [Color(hex: "#E040FB"), Color(hex: "#5E35B1"), Color(hex: "#0D0B3E")],
                                             center: UnitPoint(x: 0.4, y: 0.4), startRadius: 0, endRadius: r * 1.1))
                ForEach(Self.sparkles.indices, id: \.self) { i in
                    let s = Self.sparkles[i]
                    Circle().fill(Color.white).frame(width: r * s.z, height: r * s.z).offset(x: r * s.x, y: r * s.y)
                }
            }
        }
        .frame(width: r * 2, height: r * 2)
    }

    private static let sparkles: [(x: CGFloat, y: CGFloat, z: CGFloat)] = [
        (-0.35, -0.4, 0.3), (0.4, -0.2, 0.14), (0.15, 0.45, 0.18), (-0.5, 0.25, 0.1), (0.5, 0.35, 0.08), (-0.05, -0.05, 0.08),
    ]

    private func shine(_ r: CGFloat) -> some View {
        Circle().fill(Color.white).frame(width: r * 0.5, height: r * 0.5).offset(x: -r * 0.38, y: -r * 0.38)
    }
}

struct StarShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let c = CGPoint(x: rect.midX, y: rect.midY), outer = min(rect.width, rect.height) / 2, inner = outer * 0.45
        for i in 0..<10 {
            let a = -CGFloat.pi / 2 + CGFloat(i) * .pi / 5, len = i % 2 == 0 ? outer : inner
            let pt = CGPoint(x: c.x + cos(a) * len, y: c.y + sin(a) * len)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct HeartShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.maxY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.3),
                   control1: CGPoint(x: r.midX - r.width * 0.1, y: r.maxY - r.height * 0.15),
                   control2: CGPoint(x: r.minX, y: r.minY + r.height * 0.6))
        p.addArc(center: CGPoint(x: r.minX + r.width * 0.25, y: r.minY + r.height * 0.28), radius: r.width * 0.25,
                 startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addArc(center: CGPoint(x: r.minX + r.width * 0.75, y: r.minY + r.height * 0.28), radius: r.width * 0.25,
                 startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        p.addCurve(to: CGPoint(x: r.midX, y: r.maxY),
                   control1: CGPoint(x: r.maxX, y: r.minY + r.height * 0.6),
                   control2: CGPoint(x: r.midX + r.width * 0.1, y: r.maxY - r.height * 0.15))
        return p
    }
}

/// 감은 눈(‿), 웃는 눈(^), 입 모양에 쓰는 곡선.
struct ArcLine: Shape {
    var bulgeUp: Bool

    func path(in r: CGRect) -> Path {
        var p = Path()
        if bulgeUp {
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height))
        } else {
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY + r.height))
        }
        return p
    }
}
