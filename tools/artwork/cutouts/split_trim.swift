import AppKit
import ImageIO
import UniformTypeIdentifiers
// 사용법: swiftc -O split_trim.swift -o split_trim && ./split_trim <배경 제거된 png> <x0> <x1> <출력.png> [아래 페이드 px]
// 한 장에 여러 캐릭터가 있을 때 x0..<x1 범위만 잘라 내용 영역으로 다듬고, 이미지 아래에서 잘린 부분은 서서히 투명하게.
let a = CommandLine.arguments
let cg = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!, 0, nil)!
let W = cg.width, H = cg.height
var px = [UInt8](repeating: 0, count: W * H * 4)
let c0 = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c0.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
let sx0 = Int(a[2])!, sx1 = min(W, Int(a[3])!)
let fade = a.count > 5 ? Int(a[5])! : 0
var x0 = W, x1 = 0, y0 = H, y1 = 0
for y in 0..<H { for x in sx0..<sx1 where px[(y*W+x)*4+3] > 8 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
let w = x1 - x0 + 1, h = y1 - y0 + 1
var out = [UInt8](repeating: 0, count: w * h * 4)
for y in 0..<h { for x in 0..<w {
    let f = fade > 0 ? min(1, Double(h - 1 - y) / Double(fade)) : 1
    for k in 0..<4 { out[(y*w+x)*4+k] = UInt8(Double(px[((y+y0)*W + x+x0)*4+k]) * f) }
}}
let ctx = CGContext(data: &out, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[4]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
print(a[4], w, h)
