import SwiftUI

/// 무지개·별·하트 같은 특이한 눈. radius는 홍채(없으면 눈동자) 반지름.
struct SpecialPupil: View {
    let style: SpecialEye
    let radius: CGFloat

    static let rainbowGradient = Gradient(colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red])
    static let starFill = Color(hex: "#FFD54F")
    static let starStroke = Color(hex: "#F57F17")
    static let heartGradient = Gradient(colors: [Color(hex: "#FF6FA8"), Color(hex: "#D81B60")])
    static let catGradient = Gradient(colors: [Color(hex: "#F7E35A"), Color(hex: "#9CCC3C"), Color(hex: "#4E7A1E")])
    static let galaxyGradient = Gradient(colors: [Color(hex: "#E040FB"), Color(hex: "#5E35B1"), Color(hex: "#0D0B3E")])
    static let shineWhite = Color.white.opacity(0.9)

    static let sparkles: [(x: CGFloat, y: CGFloat, z: CGFloat)] = [
        (-0.35, -0.4, 0.3), (0.4, -0.2, 0.14), (0.15, 0.45, 0.18), (-0.5, 0.25, 0.1), (0.5, 0.35, 0.08), (-0.05, -0.05, 0.08),
    ]

    var body: some View {
        let r = radius
        ZStack {
            switch style {
            case .rainbow:
                Circle().fill(AngularGradient(gradient: Self.rainbowGradient, center: .center))
                Circle().fill(Color.black).frame(width: r * 0.8, height: r * 0.8)
                shine(r)
            case .star:
                StarShape().fill(Self.starFill).overlay(StarShape().stroke(Self.starStroke, lineWidth: max(1, r * 0.1)))
                    .frame(width: r * 2.2, height: r * 2.2)
                Circle().fill(Self.shineWhite).frame(width: r * 0.4, height: r * 0.4).offset(x: -r * 0.2, y: -r * 0.15)
            case .heart:
                HeartShape().fill(LinearGradient(gradient: Self.heartGradient, startPoint: .top, endPoint: .bottom))
                    .frame(width: r * 2.1, height: r * 2)
                Circle().fill(Self.shineWhite).frame(width: r * 0.45, height: r * 0.45).offset(x: -r * 0.4, y: -r * 0.4)
            case .cat:
                Circle().fill(RadialGradient(gradient: Self.catGradient, center: .center, startRadius: 0, endRadius: r))
                Capsule().fill(Color.black).frame(width: r * 0.28, height: r * 1.7)
                shine(r)
            case .galaxy:
                Circle().fill(RadialGradient(gradient: Self.galaxyGradient, center: UnitPoint(x: 0.4, y: 0.4), startRadius: 0, endRadius: r * 1.1))
                ForEach(Self.sparkles.indices, id: \.self) { i in
                    let s = Self.sparkles[i]
                    Circle().fill(Color.white).frame(width: r * s.z, height: r * s.z).offset(x: r * s.x, y: r * s.y)
                }
            }
        }
        .frame(width: r * 2, height: r * 2)
    }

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
