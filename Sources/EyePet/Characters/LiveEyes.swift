import AppKit

/// 캐릭터 폴더의 eyes.json: 눈동자를 지운 이미지 위에 앱이 눈동자를 직접 그려서 굴린다.
/// 좌표는 이미지 픽셀 기준(왼쪽 위 원점).
struct LiveEyes {
    struct Eye: Decodable {
        let x: Double, y: Double          // 눈동자 기본 위치
        let rangeX: Double, rangeY: Double  // 움직일 수 있는 거리
        let image: String?  // 원래 눈동자를 잘라낸 이미지 (3D 렌더처럼 도형으로 그리면 어색할 때). 있으면 도형 대신 그린다.
    }
    struct Config: Decodable {
        let base: String   // 눈동자를 지운 이미지
        let mask: String   // 눈동자를 그려도 되는 영역(흰자)만 불투명한 이미지
        let eyes: [Eye]
        let pupilRadius: Double
        let pupilColor: String
        let irisRadius: Double?
        let irisColor: String?
        let irisRingColor: String?
        /// 홍채를 위→아래 그라데이션으로 (있으면 irisColor 대신)
        let irisGradient: [String]?
        /// "anime"이면 왼쪽 위 큰 하이라이트 + 오른쪽 아래 작은 하이라이트
        let highlightStyle: String?
        let highlight: Bool?
        let blink: String?
        let tintSockets: Bool?
        let motion: CharacterMotion?
    }

    struct RenderStyle {
        let special: SpecialEye?
        let irisRadius: CGFloat?
        let irisInnerRadius: CGFloat?
        let irisColor: CGColor?
        let irisRingColor: CGColor?
        let irisGradient: [CGColor]?
        let pupilRadius: CGFloat
        let pupilColor: CGColor
        let specialRadius: CGFloat
        let highlight: Bool
        let animeHighlight: Bool
        let highlightBaseRadius: CGFloat

        init(config: Config, hasPupilImages: Bool, tint: String?) {
            let special = tint.flatMap(SpecialEye.init)
            let hexTint = special == nil ? tint : nil
            self.special = special
            self.irisRadius = config.irisRadius.map { CGFloat($0) }
            self.irisInnerRadius = config.irisRadius.map { CGFloat(config.irisRingColor == nil ? $0 : $0 * 0.82) }
            self.irisColor = (hexTint ?? config.irisColor).map { CGColor.hex($0) }
            self.irisRingColor = config.irisRingColor.map { CGColor.hex($0) }
            if let hexTint {
                self.irisGradient = [CGColor.hex(hexTint), CGColor.hex(hexTint, brightness: 0.65)]
            } else if let stops = config.irisGradient, !stops.isEmpty {
                self.irisGradient = stops.map { CGColor.hex($0) }
            } else {
                self.irisGradient = nil
            }
            self.pupilRadius = CGFloat(config.pupilRadius)
            self.pupilColor = CGColor.hex(config.irisRadius == nil ? (hexTint ?? config.pupilColor) : config.pupilColor)
            self.specialRadius = CGFloat(config.irisRadius ?? (hasPupilImages ? config.pupilRadius : config.pupilRadius * 1.5))
            self.highlight = config.highlight ?? true
            self.animeHighlight = config.highlightStyle == "anime"
            self.highlightBaseRadius = CGFloat(config.irisRadius ?? config.pupilRadius)
        }
    }

    let base: CGImage
    let mask: CGImage
    let maskCrop: CGImage
    let maskRect: CGRect
    let baseSize: CGSize
    let config: Config
    private(set) var pupilImages: [Int: CGImage]
    private(set) var tint: String?
    private(set) var style: RenderStyle

    init?(folder: URL, idle: CGImage?) {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("eyes.json")),
              let config = try? JSONDecoder().decode(Config.self, from: data),
              let base = Sprite.image(at: folder.appendingPathComponent(config.base), over: idle),
              let mask = Sprite.image(at: folder.appendingPathComponent(config.mask))
        else { return nil }
        var images: [Int: CGImage] = [:]
        for (index, eye) in config.eyes.enumerated() {
            if let name = eye.image, let image = Sprite.image(at: folder.appendingPathComponent(name)) { images[index] = image }
        }
        self.base = base
        self.mask = mask
        let baseSize = CGSize(width: base.width, height: base.height)
        let cropped = Self.cropMask(mask, targetSize: baseSize)
        self.maskCrop = cropped.image
        self.maskRect = cropped.rect
        self.baseSize = baseSize
        self.pupilImages = images
        self.config = config
        self.style = RenderStyle(config: config, hasPupilImages: !images.isEmpty, tint: nil)
    }

    /// 눈 색을 바꾼 사본. 특이한 눈(SpecialEye)이면 눈동자 이미지는 그대로 두고 그릴 때 통째로 바꾼다. 눈동자 이미지는 어두운 부분을 그 색의 홍채로 칠하고, 가운데에 검은 동공·반사광은 남긴다.
    func tinted(_ hex: String?) -> LiveEyes {
        guard let hex else { return self }
        var copy = self
        copy.tint = hex
        copy.style = RenderStyle(config: config, hasPupilImages: !pupilImages.isEmpty, tint: hex)
        guard config.tintSockets != true, copy.style.special == nil else { return copy }
        copy.pupilImages = pupilImages.mapValues { Self.recolor($0, hex: hex) ?? $0 }
        return copy
    }

    private static func cropMask(_ mask: CGImage, targetSize: CGSize) -> (image: CGImage, rect: CGRect) {
        let w = mask.width, h = mask.height
        let fullTarget = CGRect(origin: .zero, size: targetSize)
        guard let alpha = mask.alphaPixels(width: w, height: h) else { return (mask, fullTarget) }
        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            let row = y * w
            var rowHasAlpha = false
            for x in 0..<w where alpha[row + x] > 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                rowHasAlpha = true
            }
            if rowHasAlpha {
                if y < minY { minY = y }
                maxY = y
            }
        }
        guard maxX >= minX, maxY >= minY else { return (mask, fullTarget) }
        let rx = max(0, minX - 1), ry = max(0, minY - 1)
        let x2 = min(w, maxX + 2), y2 = min(h, maxY + 2)
        let maskRect = CGRect(x: rx, y: ry, width: x2 - rx, height: y2 - ry)
        guard let cropped = mask.cropping(to: maskRect) else { return (mask, fullTarget) }
        let sx = targetSize.width / max(1, CGFloat(w))
        let sy = targetSize.height / max(1, CGFloat(h))
        let targetRect = CGRect(x: maskRect.minX * sx, y: maskRect.minY * sy,
                                width: maskRect.width * sx, height: maskRect.height * sy)
        return (cropped, targetRect)
    }

    private static func recolor(_ image: CGImage, hex: String) -> CGImage? {
        let w = image.width, h = image.height
        let rgbTint = parseHexRGB(hex)
        let tr = rgbTint.r * 255, tg = rgbTint.g * 255, tb = rgbTint.b * 255
        guard let ctx = CGContext.rgba(width: w, height: h, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB()),
              let px = ctx.data?.assumingMemoryBound(to: UInt8.self)
        else { return nil }
        ctx.setBlendMode(.copy)
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let cx = Double(w) / 2, cy = Double(h) / 2, r = max(1, Double(min(w, h)) / 2 - 2)
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        for y in 0..<h { for x in 0..<w {
            let o = (y * w + x) * 4, al = Double(px[o + 3]) / 255
            guard al > 0 else { continue }
            let invA = 1.0 / al
            let r0 = Double(px[o]) * invA
            let g0 = Double(px[o + 1]) * invA
            let b0 = Double(px[o + 2]) * invA
            let l = (r0 + g0 + b0) / (3 * 255)
            let d = hypot(Double(x) + 0.5 - cx, Double(y) + 0.5 - cy) / r
            let shade = 0.55 + 1.6 * l                 // 원래 음영을 살린다
            let rim = 1 - 0.35 * smooth(0.7, 1.0, d)   // 바깥 테두리는 살짝 어둡게
            let hole = smooth(0.38, 0.48, d)           // 가운데 동공은 검게
            let shine = smooth(0.45, 0.85, l)          // 밝은 반사광은 그대로
            let factor = shade * rim
            let invShine = 1 - shine
            let nr = min(255, tr * factor) * hole
            let ng = min(255, tg * factor) * hole
            let nb = min(255, tb * factor) * hole
            px[o]     = UInt8(max(0, min(255, (nr * invShine + r0 * shine) * al)))
            px[o + 1] = UInt8(max(0, min(255, (ng * invShine + g0 * shine) * al)))
            px[o + 2] = UInt8(max(0, min(255, (nb * invShine + b0 * shine) * al)))
        }}
        return ctx.makeImage()
    }
}
