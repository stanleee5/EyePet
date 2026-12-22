import AppKit
import Testing
@testable import EyePet

@MainActor
struct OverlayTests {
    private enum Pixel {
        case black, white, clear
        var bytes: [UInt8] {
            switch self {
            case .black: return [0, 0, 0, 255]
            case .white: return [255, 255, 255, 255]
            case .clear: return [0, 0, 0, 0]
            }
        }
    }

    private func png(_ colors: [Pixel], at url: URL) throws {
        let bytes = Data(colors.flatMap(\.bytes))
        let provider = try #require(CGDataProvider(data: bytes as CFData))
        let image = try #require(CGImage(width: colors.count, height: 1, bitsPerComponent: 8,
            bitsPerPixel: 32, bytesPerRow: colors.count * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: provider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent))
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(dest, image, nil)
        try #require(CGImageDestinationFinalize(dest))
    }

    @Test func transparentPixelsKeepIdleAndFullPoseTakesPriority() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("face")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let library = CharacterLibrary(root: root, bundled: nil)
        try png([.white, .black], at: folder.appendingPathComponent("idle.png"))
        try png([.clear, .white], at: folder.appendingPathComponent("closed.overlay.png"))
        let info = try #require(library.characters().first)
        let assets = CharacterAssets(folder: folder, files: info.files)
        let frame = try #require(assets.sprites[.closed]?.frames.first)
        let context = try #require(CGContext(data: nil, width: 2, height: 1, bitsPerComponent: 8,
            bytesPerRow: 8, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(frame, in: CGRect(x: 0, y: 0, width: 2, height: 1))
        let pixels = Data(bytes: try #require(context.data), count: 8)
        #expect(pixels == Data(Pixel.white.bytes + Pixel.white.bytes))
        try png([.black, .black], at: folder.appendingPathComponent("closed.png"))
        #expect(library.characters().first?.files[.closed]?.lastPathComponent == "closed.png")
    }

    @Test func animatedSpriteUsesVariableFrameDurationsAndLoops() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("idle.gif")
        let dest = try #require(CGImageDestinationCreateWithURL(url as CFURL, "com.compuserve.gif" as CFString, 3, nil))
        let options = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]]
        CGImageDestinationSetProperties(dest, options as CFDictionary)
        for (index, delay) in [0.25, 0.5, 0.25].enumerated() {
            let frame = root.appendingPathComponent("frame-\(index).png")
            try png([index == 1 ? .black : .white, index == 2 ? .black : .white], at: frame)
            let image = try #require(Sprite.image(at: frame))
            let properties = [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]]
            CGImageDestinationAddImage(dest, image, properties as CFDictionary)
        }
        try #require(CGImageDestinationFinalize(dest))
        let sprite = try #require(Sprite(url: url))
        try #require(sprite.frames.count == 3)
        for (time, index) in [(0.0, 0), (0.24, 0), (0.25, 1), (0.74, 1), (0.75, 2), (1.0, 0), (3.5, 1)] {
            #expect(sprite.frame(at: time) === sprite.frames[index])
        }
    }

    @Test func incompatibleOverlayDoesNotReplaceTheFace() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let idle = root.appendingPathComponent("idle.png")
        let layer = root.appendingPathComponent("done.overlay.png")
        try png([.black, .white], at: idle)
        try png([.white], at: layer)
        let face = try #require(Sprite.image(at: idle))
        #expect(Sprite(url: layer, over: face) == nil)
        #expect(Sprite(url: layer) == nil)
    }
}
