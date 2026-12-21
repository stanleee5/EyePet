import AppKit
import ImageIO
import UniformTypeIdentifiers
// 투명 배경 캐릭터 둘레에 얇은 단색 테두리를 두른다 (검은 양복처럼 어두운 그림이 어두운 화면에서 묻히지 않게).
// 사용법: swiftc -O add_outline.swift -o add_outline && ./add_outline <두께 px> <색 hex> <이미지.png> ...
// 같은 캐릭터의 idle/closed/eyes_base 등 모두에 같은 값으로 돌려야 상태가 바뀔 때 테두리가 튀지 않는다. 한 번만 돌릴 것(두 번 돌리면 두꺼워진다).
let a = CommandLine.arguments
let radius = Double(a[1])!
let hex = UInt32(a[2], radix: 16)!
let rgb = [Double(hex >> 16 & 255), Double(hex >> 8 & 255), Double(hex & 255)]

for path in a.dropFirst(3) {
    let url = URL(fileURLWithPath: path)
    let src = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(url as CFURL, nil)!, 0, nil)!
    let W = src.width, H = src.height
    var px = [UInt8](repeating: 0, count: W * H * 4)
    let ctx = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))
    // 테두리 불투명도: 반지름 안 원판 안의 이웃 중 가장 진한 알파 (가장자리는 거리로 부드럽게)
    let r = Int(radius.rounded(.up)) + 1
    var offsets: [(Int, Int, Double)] = []
    for dy in -r...r { for dx in -r...r {
        let w = min(1, max(0, radius + 0.5 - hypot(Double(dx), Double(dy))))
        if w > 0 { offsets.append((dx, dy, w)) }
    }}
    var ring = [Double](repeating: 0, count: W * H)
    for y in 0..<H { for x in 0..<W {
        var m = 0.0
        for (dx, dy, w) in offsets {
            let xx = x + dx, yy = y + dy
            guard xx >= 0, yy >= 0, xx < W, yy < H else { continue }
            m = max(m, Double(px[(yy * W + xx) * 4 + 3]) / 255 * w)
            if m >= 1 { break }
        }
        ring[y * W + x] = m
    }}
    // 원래 그림을 테두리 위에 얹는다 (premultiplied: out = src + ring색 × (1 - srcα))
    for i in 0..<(W * H) {
        let sa = Double(px[i*4+3]) / 255, ra = ring[i] * (1 - sa)
        guard ra > 0 else { continue }
        for k in 0..<3 { px[i*4+k] = UInt8(min(255, (Double(px[i*4+k]) + rgb[k] * ra).rounded())) }
        px[i*4+3] = UInt8(min(255, ((sa + ra) * 255).rounded()))
    }
    let out = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
    let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, out, nil); CGImageDestinationFinalize(d)
    print(path, W, H)
}
