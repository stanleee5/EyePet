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
        /// 홍채 바깥 테두리 색 (애니메이션 눈처럼 진한 테두리)
        let irisRingColor: String?
        /// 홍채를 위→아래 그라데이션으로 (있으면 irisColor 대신)
        let irisGradient: [String]?
        /// "anime"이면 왼쪽 위 큰 하이라이트 + 오른쪽 아래 작은 하이라이트
        let highlightStyle: String?
        let highlight: Bool?
    }

    let base: CGImage
    let mask: CGImage
    let config: Config
    private(set) var pupilImages: [Int: CGImage]  // 눈 번호 → 눈동자 이미지
    /// 사용자가 고른 눈 색. 있으면 홍채(홍채가 없으면 눈동자) 색을 이 색으로 그린다.
    private(set) var tint: String?

    init?(folder: URL, idle: CGImage?) {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("eyes.json")),
              let config = try? JSONDecoder().decode(Config.self, from: data),
              let base = Sprite.image(at: folder.appendingPathComponent(config.base), over: idle),
              let mask = Sprite.image(at: folder.appendingPathComponent(config.mask))
        else { return nil }
        self.base = base
        self.mask = mask
        self.config = config
        var images: [Int: CGImage] = [:]
        for (index, eye) in config.eyes.enumerated() {
            if let name = eye.image, let image = Sprite.image(at: folder.appendingPathComponent(name)) { images[index] = image }
        }
        pupilImages = images
    }

    /// 눈 색을 바꾼 사본. 특이한 눈(SpecialEye)이면 눈동자 이미지는 그대로 두고 그릴 때 통째로 바꾼다. 눈동자 이미지는 어두운 부분을 그 색의 홍채로 칠하고, 가운데에 검은 동공·반사광은 남긴다.
    func tinted(_ hex: String?) -> LiveEyes {
        guard let hex else { return self }
        var copy = self
        copy.tint = hex
        guard SpecialEye(rawValue: hex) == nil else { return copy }
        copy.pupilImages = pupilImages.mapValues { Self.recolor($0, hex: hex) ?? $0 }
        return copy
    }

    private static func recolor(_ image: CGImage, hex: String) -> CGImage? {
        let w = image.width, h = image.height
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        let tint = [Double((value >> 16) & 0xFF), Double((value >> 8) & 0xFF), Double(value & 0xFF)]
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let cx = Double(w) / 2, cy = Double(h) / 2, r = Double(min(w, h)) / 2 - 2
        func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
        for y in 0..<h { for x in 0..<w {
            let o = (y * w + x) * 4, al = Double(px[o + 3]) / 255
            guard al > 0 else { continue }
            let rgb = (0..<3).map { Double(px[o + $0]) / al }
            let l = (rgb[0] + rgb[1] + rgb[2]) / 3 / 255
            let d = hypot(Double(x) + 0.5 - cx, Double(y) + 0.5 - cy) / r
            let shade = 0.55 + 1.6 * l                 // 원래 음영을 살린다
            let rim = 1 - 0.35 * smooth(0.7, 1.0, d)   // 바깥 테두리는 살짝 어둡게
            let hole = smooth(0.38, 0.48, d)           // 가운데 동공은 검게
            let shine = smooth(0.45, 0.85, l)          // 밝은 반사광은 그대로
            for k in 0..<3 {
                let c = min(255, tint[k] * shade * rim) * hole
                px[o + k] = UInt8(max(0, min(255, (c * (1 - shine) + rgb[k] * shine) * al)))
            }
        }}
        return ctx.makeImage()
    }
}
