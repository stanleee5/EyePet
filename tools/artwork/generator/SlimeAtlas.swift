import CoreGraphics
import Foundation

struct SlimeAtlas {
    private static let crop = CGRect(x: 144, y: 34, width: 612, height: 580)
    private static let width = Int(crop.width), height = Int(crop.height)
    private static let eyes = [
        CGRect(x: 232, y: 293, width: 73, height: 80),
        CGRect(x: 455, y: 318, width: 87, height: 88)
    ].map { $0.offsetBy(dx: -crop.minX, dy: -crop.minY) }

    let layers: [String: CGImage]
    let config: [String: Any]

    private static func canvas(_ w: Int = width, _ h: Int = height) -> CGContext? {
        CGContext.rgba(width: w, height: h, bytesPerRow: w * 4)
    }

    private static func face(from original: CGImage) -> CGImage? {
        guard original.width == 900, original.height == 645,
              let image = original.cropping(to: crop), let ctx = canvas(),
              let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        ctx.draw(image, in: CGRect(origin: .zero, size: crop.size))
        // 외부와 안테나 안쪽에 연결된 배경만 투명하게 만든다. 몸통 속 흰 반사광은 남긴다.
        var pending = [0, 100 * width + 450]
        while let i = pending.popLast() {
            let p = bytes.advanced(by: i * 4)
            guard p[3] != 0, min(p[0], p[1], p[2]) > 118 else { continue }
            p.update(repeating: 0, count: 4)
            if i % width > 0 { pending.append(i - 1) }
            if i % width < width - 1 { pending.append(i + 1) }
            if i >= width { pending.append(i - width) }
            if i < width * (height - 1) { pending.append(i + width) }
        }
        // 흰 바탕에 렌더링된 외곽선의 경계 픽셀을 검은 선의 투명도로 환산한다.
        for i in width..<(width * (height - 1)) where bytes[i * 4 + 3] == 255 {
            guard bytes[(i - 1) * 4 + 3] == 0 || bytes[(i + 1) * 4 + 3] == 0 ||
                  bytes[(i - width) * 4 + 3] == 0 || bytes[(i + width) * 4 + 3] == 0 else { continue }
            let p = bytes.advanced(by: i * 4)
            let gray = min(p[0], p[1], p[2])
            for c in 0..<3 { p[c] -= gray }
            p[3] -= gray
        }
        return ctx.makeImage()
    }

    init?(original: CGImage) {
        guard let face = Self.face(from: original), let context = Self.canvas(),
              let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        context.draw(face, in: CGRect(origin: .zero, size: Self.crop.size))
        guard let sockets = Self.canvas(), let mask = Self.canvas() else { return nil }
        sockets.draw(face, in: CGRect(origin: .zero, size: Self.crop.size))
        sockets.setFillColor(gray: 0, alpha: 1)
        mask.setFillColor(gray: 1, alpha: 1)
        var images: [String: CGImage] = [:]
        var points: [[String: Any]] = []
        for (index, eye) in Self.eyes.enumerated() {
            // 눈 테두리는 얼굴에 고정하고 별만 별도 레이어에서 움직인다.
            let socket = CGRect(x: eye.minX, y: CGFloat(Self.height) - eye.maxY,
                                width: eye.width, height: eye.height)
            sockets.fillEllipse(in: socket)
            mask.fillEllipse(in: socket.insetBy(dx: 1.5, dy: 1.5))
            guard let part = face.cropping(to: eye), let star = Self.star(from: part) else { return nil }
            let name = "pupil_\(index).png"
            images[name] = star
            points.append(["x": eye.midX, "y": eye.midY, "rangeX": 9, "rangeY": 9, "image": name])
            // 타원 가장자리의 실제 피부색을 가로와 세로 양쪽에서 보간한다.
            let rx = eye.width / 2 + 4, ry = eye.height / 2 + 4
            for y in Int(eye.midY - ry)...Int(eye.midY + ry) {
                let dy = (Double(y) + 0.5 - eye.midY) / ry
                guard abs(dy) < 1 else { continue }
                let half = rx * sqrt(1 - dy * dy)
                let left = Int(floor(eye.midX - half)) - 1, right = Int(ceil(eye.midX + half))
                for x in (left + 1)..<right {
                    let dx = (Double(x) + 0.5 - eye.midX) / rx
                    guard dx * dx + dy * dy < 1 else { continue }
                    let span = ry * sqrt(1 - dx * dx)
                    let top = Int(floor(eye.midY - span)) - 1, bottom = Int(ceil(eye.midY + span))
                    for c in 0..<3 {
                        func sample(_ x: Int, _ y: Int) -> Double { Double(pixels[(y * Self.width + x) * 4 + c]) }
                        let h = (sample(left, y) * Double(right - x) + sample(right, y) * Double(x - left)) / Double(right - left)
                        let v = (sample(x, top) * Double(bottom - y) + sample(x, bottom) * Double(y - top)) / Double(bottom - top)
                        pixels[(y * Self.width + x) * 4 + c] = UInt8(((h + v) / 2).rounded())
                    }
                }
            }
        }
        guard let open = sockets.makeImage(), let bounds = mask.makeImage(),
              let base = context.makeImage(),
              let blink = Self.expression(on: base, smiling: false),
              let smile = Self.expression(on: base, smiling: true) else { return nil }
        images["idle.png"] = face
        images["eyes_base.png"] = open
        images["eyes_mask.png"] = bounds
        images["closed.png"] = blink
        images["done.png"] = smile
        layers = images
        config = [
            "base": "eyes_base.overlay.png", "mask": "eyes_mask.png", "eyes": points,
            "pupilRadius": 22, "pupilColor": "#000000", "highlight": false, "tintSockets": true,
            "motion": ["cursorCenterY": 57, "stretch": true, "steadyDuringExercise": true],
        ]
    }

    private static func star(from eye: CGImage) -> CGImage? {
        let w = eye.width, h = eye.height
        guard let cut = canvas(w, h), let data = cut.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        cut.addEllipse(in: rect.insetBy(dx: 1, dy: 1))
        cut.clip()
        cut.draw(eye, in: rect)
        // 검정 바탕에서 금색과 흰 반사광의 밝기를 알파로 복원한다.
        for i in 0..<(w * h) {
            let p = data.advanced(by: i * 4)
            if p[0] < 75 || (p[0] < 200 && p[1] > p[0]) {
                p.update(repeating: 0, count: 4)
            } else {
                p[3] = max(p[0], p[1], p[2])
            }
        }
        let size = Int(Double(min(w, h)) * 0.70)
        guard let star = cut.makeImage(), let scaled = canvas(size, size) else { return nil }
        scaled.interpolationQuality = .high
        scaled.draw(star, in: CGRect(x: 0, y: 0, width: size, height: size))
        return scaled.makeImage()
    }

    private static func expression(on base: CGImage, smiling: Bool) -> CGImage? {
        guard let ctx = canvas() else { return nil }
        ctx.draw(base, in: CGRect(origin: .zero, size: crop.size))
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        ctx.setStrokeColor(red: 0.03, green: 0.08, blue: 0.02, alpha: 1)
        ctx.setLineWidth(12)
        ctx.setLineCap(.round)
        for eye in eyes {
            let y = eye.midY + (smiling ? 12 : 0)
            ctx.move(to: CGPoint(x: eye.minX + 6, y: y - 4))
            ctx.addQuadCurve(to: CGPoint(x: eye.maxX - 6, y: y + 4),
                             control: CGPoint(x: eye.midX, y: y + (smiling ? -62 : 14)))
            ctx.strokePath()
        }
        return ctx.makeImage()
    }
}
