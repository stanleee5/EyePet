import CoreGraphics

extension CGColorSpace {
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
}

extension CGContext {
    /// bytesPerRow가 0이면 CoreGraphics가 정렬에 맞게 정한다. 픽셀을 직접 읽을 때는 width * 4를 넘긴다.
    static func rgba(width: Int, height: Int, bytesPerRow: Int = 0, space: CGColorSpace = .srgb) -> CGContext? {
        guard width > 0, height > 0 else { return nil }
        return CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
                         space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
}

extension CGImage {
    func alphaPixels(width: Int, height: Int) -> [UInt8]? {
        var pixels = [UInt8](repeating: 0, count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? pixels : nil
    }
}
