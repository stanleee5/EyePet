import AppKit
import ImageIO
import UniformTypeIdentifiers
// 사용법: swiftc -O white_bg_cutout.swift -o white_bg_cutout && ./white_bg_cutout <입력> <출력.png> <아래쪽 자를 y> [배경으로 볼 최소 밝기, 기본 95]
// (연기처럼 반투명 회색을 살릴 땐 낮게, 방패처럼 밝은 회색 물체의 외곽선이 끊겨 있으면 높게)
// 흰 배경 제거. 배경 쪽(가장자리에서 밝은 무채색으로 이어진 영역)은 "흰색 + 반투명 색"으로 분리(color-to-alpha)해서
// 담배 연기 같은 반투명 회색은 살리고 흰색만 투명하게 만든다. 진한 외곽선에서 멈추므로 그림 안의 흰색(눈, 담배)은 그대로.
let a = CommandLine.arguments
let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!
let src = CGImageSourceCreateImageAtIndex(s, 0, nil)!
let W = src.width, H = min(src.height, Int(a[3])!)  // 워터마크 위에서 자른다
var px = [UInt8](repeating: 0, count: src.width * src.height * 4)
let c0 = CGContext(data: &px, width: src.width, height: src.height, bitsPerComponent: 8, bytesPerRow: src.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c0.draw(src, in: CGRect(x: 0, y: 0, width: src.width, height: src.height))
func ch(_ i: Int) -> (Int, Int, Int) { (Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) }

// 1) 배경 영역: 위/왼/오른쪽 가장자리에서 밝은 무채색(흰 배경, 연기, 외곽선의 밝은 가장자리)으로 이어진 픽셀
let minBright = a.count > 4 ? Int(a[4])! : 95
func passable(_ i: Int) -> Bool {
    let (r, g, b) = ch(i)
    let mx = max(r, g, b), mn = min(r, g, b)
    return mn > minBright && mx - mn < 40
}
var bg = [Bool](repeating: false, count: W * H)
var stack: [Int] = []
for x in 0..<W { stack.append(x) }
for y in 0..<H { stack += [y * W, y * W + W - 1] }
// 시작점은 가장자리의 거의 순백색 픽셀만 (칼날처럼 밝은 회색 물체가 가장자리에 걸쳐 있으면 그 안으로 번지지 않게)
stack = stack.filter { min(ch($0).0, ch($0).1, ch($0).2) > 245 }
while let i = stack.popLast() {
    if bg[i] || !passable(i) { continue }
    bg[i] = true
    let x = i % W, y = i / W
    if x > 0 { stack.append(i - 1) }; if x < W - 1 { stack.append(i + 1) }
    if y > 0 { stack.append(i - W) }; if y < H - 1 { stack.append(i + W) }
}

// 1-2) 배경 바로 옆 2px의 중간 회색(연기가 머리카락 가장자리와 겹친 부분)도 배경처럼 분리한다.
// 영역을 넓히며 퍼뜨리면 연기 줄기를 따라 머리카락 안까지 번지므로, 경계에서 2px만.
var edge = bg
for _ in 0..<2 {
    var next = edge
    for i in 0..<(W * H) where !edge[i] {
        let (r, g, b) = ch(i)
        guard min(r, g, b) > 50, max(r, g, b) - min(r, g, b) < 40 else { continue }
        let x = i % W, y = i / W
        if (x > 0 && edge[i - 1]) || (x < W - 1 && edge[i + 1]) || (y > 0 && edge[i - W]) || (y < H - 1 && edge[i + W]) {
            next[i] = true
        }
    }
    edge = next
}
bg = edge

// 2) color-to-alpha (흰색 기준): 픽셀 = alpha * 색 + (1 - alpha) * 흰색
var out = [UInt8](repeating: 0, count: W * H * 4)
for i in 0..<(W * H) {
    let (r, g, b) = ch(i)
    guard bg[i] else { out[i*4] = UInt8(r); out[i*4+1] = UInt8(g); out[i*4+2] = UInt8(b); out[i*4+3] = 255; continue }
    let alpha = Double(255 - min(r, g, b)) / 255
    guard alpha > 0.03 else { continue }  // 거의 흰색 = 투명
    // premultiplied: 색 * alpha = 픽셀 - (1 - alpha) * 255
    func un(_ c: Int) -> UInt8 { UInt8(max(0, min(255, Double(c) - (1 - alpha) * 255))) }
    out[i*4] = un(r); out[i*4+1] = un(g); out[i*4+2] = un(b); out[i*4+3] = UInt8(alpha * 255)
}

// 3) 내용 영역으로 자르기
var x0 = W, x1 = 0, y0 = H
for y in 0..<H { for x in 0..<W where out[(y*W+x)*4+3] > 8 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y) } }
let cw = x1 - x0 + 1, chh = H - y0
var crop = [UInt8](repeating: 0, count: cw * chh * 4)
for y in 0..<chh { for x in 0..<cw { for k in 0..<4 { crop[(y*cw+x)*4+k] = out[((y+y0)*W + x+x0)*4+k] } } }
let ctx = CGContext(data: &crop, width: cw, height: chh, bitsPerComponent: 8, bytesPerRow: cw * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
print("background px", bg.filter { $0 }.count, "crop", x0, y0, cw, chh)
