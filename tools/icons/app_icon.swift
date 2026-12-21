import CoreGraphics
import Foundation
import ImageIO

// 페페 원본의 비율과 투명 배경을 유지해 macOS iconset을 만든다.
let source = URL(fileURLWithPath: "Resources/AppIcon.png")
let output = URL(fileURLWithPath: "build/EyePet.iconset")
guard let file = CGImageSourceCreateWithURL(source as CFURL, nil),
      let face = CGImageSourceCreateImageAtIndex(file, 0, nil) else {
    fatalError("페페 이미지 로드 실패: \(source.path)")
}
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = points * scale
        let size = CGFloat(pixels)
        let factor = size / CGFloat(max(face.width, face.height))
        let width = CGFloat(face.width) * factor
        let height = CGFloat(face.height) * factor
        let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.draw(face, in: CGRect(x: (size - width) / 2, y: (size - height) / 2,
                                      width: width, height: height))
        let suffix = scale == 2 ? "@2x" : ""
        let url = output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png")
        let destination = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        guard CGImageDestinationFinalize(destination) else { fatalError("아이콘 저장 실패: \(url.path)") }
    }
}
