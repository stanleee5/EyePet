import AppKit
import ImageIO

/// 캐릭터 폴더의 frame_back.png(뒤 배경, 불투명한 부분이 캐릭터가 보이는 영역)와 frame_front.png(앞에 덮는 틀).
/// 상태 이미지와 같은 크기여야 한다.
struct FrameLayers {
    let back: CGImage
    let front: CGImage

    init?(folder: URL) {
        guard let back = Sprite(url: folder.appendingPathComponent("frame_back.png"))?.frames.first,
              let front = Sprite(url: folder.appendingPathComponent("frame_front.png"))?.frames.first
        else { return nil }
        self.back = back
        self.front = front
    }
}

/// 정지 이미지 또는 GIF 애니메이션의 프레임 묶음.
final class Sprite {
    private(set) var frames: [CGImage] = []
    private var delays: [Double] = []
    private var total: Double = 0

    // .overlay.png는 idle과 같은 캔버스에 달라진 픽셀만 저장한 정적 이미지다.
    static func isOverlay(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().hasSuffix(".overlay.png")
    }

    static func image(at url: URL, over idle: CGImage? = nil) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        guard isOverlay(url) else { return image }
        guard let idle, idle.width == image.width, idle.height == image.height,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: idle.width, height: idle.height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let rect = CGRect(x: 0, y: 0, width: idle.width, height: idle.height)
        context.draw(idle, in: rect)
        context.draw(image, in: rect)
        return context.makeImage()
    }

    init?(url: URL, over idle: CGImage? = nil) {
        if Self.isOverlay(url) {
            guard let image = Self.image(at: url, over: idle) else { return nil }
            frames = [image]
            footCenter = Self.footCenter(of: image)
            return
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        for i in 0..<CGImageSourceGetCount(source) {
            guard let image = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            frames.append(image)
            delays.append(Self.frameDelay(source, i))
        }
        guard !frames.isEmpty else { return nil }
        total = delays.reduce(0, +)
        footCenter = Self.footCenter(of: frames[0])
    }

    /// 그림 맨 아래(발·잘린 몸통) 가로 중심, 폭 대비 0~1. 그림자를 그 아래에 놓는다.
    private(set) var footCenter: CGFloat = 0.5

    var aspect: CGFloat { CGFloat(frames[0].width) / CGFloat(max(1, frames[0].height)) }

    private static func footCenter(of image: CGImage) -> CGFloat {
        // 작게 줄여서 알파만 본다
        let w = min(200, image.width)
        let h = max(1, Int((Double(image.height) * Double(w) / Double(image.width)).rounded()))
        var px = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)
        else { return 0.5 }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        // 메모리 첫 줄이 그림 맨 위. 아래에서부터 올라가며, 불투명 픽셀 수가 가장 넓은 줄의 60% 이상인 첫 줄(몸통 밑단)의
        // 좌우 끝 가운데. 컵처럼 아래로 튀어나온 좁은 물건이나 옆으로 뻗은 팔꿈치에 끌려가지 않는다.
        let counts = (0..<h).map { y in (0..<w).reduce(0) { $0 + (px[y * w + $1] > 128 ? 1 : 0) } }
        guard let widest = counts.max(), widest > 0,
              let y = (0..<h).last(where: { counts[$0] * 10 >= widest * 6 }),
              let minX = (0..<w).first(where: { px[y * w + $0] > 128 }),
              let maxX = (0..<w).last(where: { px[y * w + $0] > 128 })
        else { return 0.5 }
        return (CGFloat(minX + maxX) + 1) / 2 / CGFloat(w)
    }

    func frame(at time: Double) -> CGImage {
        guard frames.count > 1, total > 0 else { return frames[0] }
        var t = time.truncatingRemainder(dividingBy: total)
        for (index, delay) in delays.enumerated() {
            if t < delay { return frames[index] }
            t -= delay
        }
        return frames[frames.count - 1]
    }

    private static func frameDelay(_ source: CGImageSource, _ index: Int) -> Double {
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double)
            ?? 0.1
        return delay < 0.02 ? 0.1 : delay  // 브라우저와 같은 방식으로 너무 짧은 딜레이 보정
    }
}
