import CoreGraphics
import Foundation

struct SnailAtlas {
    private static let bounds = CGRect(x: 28, y: 45, width: 1200, height: 1160)
    let layers: [String: CGImage]
    let config: [String: Any]
    private enum Expression { case idle, closed, done }

    // 원화의 각 눈꺼풀 경계와 흰자 아래쪽 곡선. 좌표는 자르기 전 왼쪽 위 기준.
    private struct Socket {
        let left, right, topLeft, topRight, bottom: CGPoint
        let pupil: CGPoint

        var opening: CGPath {
            let path = CGMutablePath()
            path.move(to: left)
            path.addCurve(to: right, control1: topLeft, control2: topRight)
            let dx = (right.x - left.x) * 0.29
            let dy = (bottom.y - left.y) * 0.55
            path.addCurve(to: bottom, control1: CGPoint(x: right.x - 9, y: right.y + dy),
                          control2: CGPoint(x: bottom.x + dx, y: bottom.y))
            path.addCurve(to: left, control1: CGPoint(x: bottom.x - dx, y: bottom.y),
                          control2: CGPoint(x: left.x, y: left.y + dy))
            path.closeSubpath()
            return path
        }
    }

    private static let sockets = [
        Socket(left: CGPoint(x: 72, y: 332), right: CGPoint(x: 440, y: 342),
               topLeft: CGPoint(x: 75, y: 292), topRight: CGPoint(x: 431, y: 298),
               bottom: CGPoint(x: 247, y: 505), pupil: CGPoint(x: 205, y: 348)),
        Socket(left: CGPoint(x: 475, y: 321), right: CGPoint(x: 899, y: 321),
               topLeft: CGPoint(x: 488, y: 272), topRight: CGPoint(x: 879, y: 271),
               bottom: CGPoint(x: 673, y: 515), pupil: CGPoint(x: 617, y: 332))
    ]

    private static func layer(_ source: CGImage? = nil, draw: (CGContext) -> Void) -> CGImage? {
        guard let ctx = CGContext.rgba(width: Int(bounds.width), height: Int(bounds.height)) else { return nil }
        if let source { ctx.draw(source, in: CGRect(origin: .zero, size: bounds.size)) }
        ctx.translateBy(x: -bounds.minX, y: bounds.maxY)
        ctx.scaleBy(x: 1, y: -1)
        draw(ctx)
        return ctx.makeImage()
    }

    init?(image: CGImage, shell: CGImage) {
        guard image.width == 1254, image.height == 1254, let crop = image.cropping(to: Self.bounds),
              let face = Self.layer(crop, draw: { Self.finish($0, shellOnly: false) }),
              let mask = Self.layer(draw: { ctx in
                  for socket in Self.sockets { ctx.addPath(socket.opening) }
                  ctx.fillPath()
              }),
              let base = Self.expression(pose: .idle),
              let lids = Self.expression(pose: .closed),
              let happy = Self.expression(pose: .done),
              let rest = Self.layer(draw: { ctx in
                  ctx.translateBy(x: Self.bounds.midX, y: Self.bounds.maxY + 38)
                  ctx.scaleBy(x: 1, y: -1)
                  ctx.draw(shell, in: CGRect(x: -438, y: 0, width: 876, height: 876))
                  Self.finish(ctx, shellOnly: true)
              }) else { return nil }

        let points = Self.sockets.map { socket in
            // 흰자 중심을 기준으로 움직이고 가장자리에서도 동공 중심은 눈꺼풀 안에 둔다.
            let travel = socket.opening.boundingBoxOfPath.insetBy(dx: 38, dy: 38)
            return ["x": (travel.midX - Self.bounds.minX).rounded(),
                    "y": (travel.midY - Self.bounds.minY).rounded(),
                    "rangeX": (travel.width / 2).rounded(), "rangeY": (travel.height / 2).rounded()]
        }
        config = [
            "base": "eyes_base.overlay.png", "mask": "eyes_mask.png", "eyes": points,
            "blink": "blink.overlay.png", "pupilRadius": 48, "pupilColor": "#100C10",
            "irisRadius": 71, "irisColor": "#312025", "irisRingColor": "#1B1010",
            "irisGradient": ["#100C10", "#553830"], "highlightStyle": "anime", "highlight": true,
            "motion": ["cursorCenterY": 29, "restTransition": true, "steadyDuringExercise": true],
        ]
        layers = ["idle.png": face, "eyes_base.overlay.png": base, "eyes_mask.png": mask,
                  "blink.overlay.png": lids, "closed.png": rest, "done.overlay.png": happy]
    }

    private static func expression(pose: Expression) -> CGImage? {
        let open = pose == .idle
        // 원화의 왼쪽 광원과 오른쪽 껍질 반사광에 맞춘다.
        let colors: [CGFloat] = open
            ? [1, 0.99, 0.97, 1,   0.85, 0.85, 0.9, 1,   0.39, 0.49, 0.68, 1]
            : [1, 0.83, 0.63, 1,   0.81, 0.58, 0.38, 1,   0.39, 0.23, 0.17, 1]
        guard let sphere = CGGradient(colorSpace: .srgb, colorComponents: colors, locations: [0, 0.62, 1], count: 3),
              let shade = CGGradient(colorSpace: .srgb, colorComponents: [0.17, 0.07, 0.04, 0.75, 0.17, 0.07, 0.04, 0.1, 0.17, 0.07, 0.04, 0],
                                     locations: [0, 0.48, 1], count: 3) else { return nil }
        return layer { ctx in
            for socket in sockets {
                ctx.saveGState()
                ctx.addPath(socket.opening)
                ctx.clip()
                let width = socket.right.x - socket.left.x
                let center = CGPoint(x: socket.left.x + width / 2, y: socket.left.y)
                ctx.drawRadialGradient(sphere, startCenter: socket.pupil, startRadius: 22,
                                       endCenter: center, endRadius: width * 0.52, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
                ctx.drawLinearGradient(shade, start: CGPoint(x: center.x, y: center.y - 31),
                                       end: CGPoint(x: center.x, y: center.y + 34), options: [.drawsBeforeStartLocation])
                if !open {
                    let y = center.y + 65
                    ctx.setStrokeColor(red: 0.21, green: 0.11, blue: 0.07, alpha: 1)
                    ctx.setLineWidth(20)
                    ctx.setLineCap(.round)
                    ctx.move(to: CGPoint(x: center.x - 106, y: y))
                    ctx.addQuadCurve(to: CGPoint(x: center.x + 106, y: y),
                                     control: CGPoint(x: center.x, y: y + (pose == .done ? -108 : 62)))
                    ctx.strokePath()
                }
                ctx.restoreGState()
            }
        }
    }
}

private extension SnailAtlas {
    // 원본처럼 가장 밝은 반사광도 흰색 대신 하늘색으로 남긴다.
    static func finish(_ context: CGContext, shellOnly: Bool) {
        guard let data = context.data else { return }
        for y in 0..<context.height {
            let row = data.advanced(by: y * context.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            let sourceY = y + Int(bounds.minY)
            for x in stride(from: 0, to: context.width * 4, by: 4) {
                if row[x + 3] < 4 {
                    row.advanced(by: x).update(repeating: 0, count: 4)
                    continue
                }
                guard row[x + 1] > 105, shellOnly || row[x + 2] >= row[x] else { continue }
                // 눈과 몸통 근처에서는 색 보정을 점차 줄여 경계가 생기지 않게 한다.
                let sourceX = x / 4 + Int(bounds.minX)
                let spiral = min(sourceX - 610, sourceY - 510, 900 - sourceY)
                let rim = min(sourceX - 930, 920 - sourceY)
                let behindEyes = 50 - max(abs(sourceX - 437), abs(sourceY - 454))
                let coverage = shellOnly ? 1.0 : min(1, Double(max(spiral, rim, behindEyes)) / 45)
                guard coverage > 0 else { continue }
                let green = Double(row[x + 1])
                let blend = coverage * min(1, (green - 105) / 65)
                let red = Double(row[x])
                let blue = Double(row[x + 2])
                row[x] = UInt8((red - blend * 0.83 * max(0, red - 18)).rounded())
                row[x + 1] = UInt8((green - blend * 0.60 * max(0, green - 120)).rounded())
                row[x + 2] = UInt8((blue + blend * (Double(row[x + 3]) * 0.96 - blue)).rounded())
            }
        }
    }
}
