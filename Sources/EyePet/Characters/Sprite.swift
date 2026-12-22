import AppKit
import ImageIO

/// 캐릭터 폴더의 frame_back.png(뒤 배경, 불투명한 부분이 캐릭터가 보이는 영역)와 frame_front.png(앞에 덮는 틀).
/// 상태 이미지와 같은 크기여야 한다.
struct FrameLayers {
    let back: CGImage
    let front: CGImage

    init?(folder: URL) {
        guard let back = Sprite.image(at: folder.appendingPathComponent("frame_back.png")),
              let front = Sprite.image(at: folder.appendingPathComponent("frame_front.png"))
        else { return nil }
        self.back = back
        self.front = front
    }
}

final class Sprite {
    private(set) var frames: [CGImage] = []
    private var frameEnds: [Double] = []

    // .overlay.png는 idle과 같은 캔버스에 달라진 픽셀만 저장한 정적 이미지다.
    static func isOverlay(_ url: URL) -> Bool {
        url.lastPathComponent.lowercased().hasSuffix(".overlay.png")
    }

    static func isReadable(_ url: URL) -> Bool {
        CGImageSourceCreateWithURL(url as CFURL, nil).map { CGImageSourceGetCount($0) > 0 } ?? false
    }

    static func downsampled(_ url: URL, maxPixels: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ] as CFDictionary)
    }

    static func image(at url: URL, over idle: CGImage? = nil) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        guard isOverlay(url) else { return image }
        guard let idle, idle.width == image.width, idle.height == image.height,
              let context = CGContext.rgba(width: idle.width, height: idle.height) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: idle.width, height: idle.height)
        context.draw(idle, in: rect)
        context.draw(image, in: rect)
        return context.makeImage()
    }

    init(frame: CGImage) {
        frames = [frame]
        footCenter = Self.footCenter(of: frame)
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
            frameEnds.append((frameEnds.last ?? 0) + Self.frameDelay(source, i))
        }
        guard !frames.isEmpty else { return nil }
        footCenter = Self.footCenter(of: frames[0])
    }

    /// 그림 맨 아래(발·잘린 몸통) 가로 중심, 폭 대비 0~1. 그림자를 그 아래에 놓는다.
    private(set) var footCenter: CGFloat = 0.5

    var aspect: CGFloat { CGFloat(frames[0].width) / CGFloat(max(1, frames[0].height)) }

    private static func footCenter(of image: CGImage) -> CGFloat {
        let w = min(200, image.width)
        let h = max(1, Int((Double(image.height) * Double(w) / Double(image.width)).rounded()))
        guard let px = image.alphaPixels(width: w, height: h) else { return 0.5 }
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
        guard frames.count > 1, let total = frameEnds.last, total > 0 else { return frames[0] }
        let t = time.truncatingRemainder(dividingBy: total)
        var low = 0, high = frameEnds.count - 1
        while low < high {
            let mid = (low + high) / 2
            if t < frameEnds[mid] { high = mid } else { low = mid + 1 }
        }
        return frames[low]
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
