import AppKit
import ImageIO
import UniformTypeIdentifiers
// window_frame.swift로 만든 "창문 속 인물"의 창틀을 단색 선 테두리로 바꾼다 (나무 창틀·창턱·안쪽 그림자 없이 깔끔하게).
// idle.png는 그대로 두고 frame_back.png / frame_front.png만 다시 그린다. 그림 크기가 같으므로 eyes.json 좌표도 그대로 맞다.
// 사용법: swiftc -O line_frame.swift -o line_frame && ./line_frame <캐릭터 폴더> [선 두께 px = 20] [선 색 = 1E1E26]
// 테두리 위치: idle.png에서 인물이 그려진 영역(불투명 부분의 바깥 사각형). 선은 그 안쪽 가장자리에 그린다.
let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let lineWidth = a.count > 2 ? CGFloat(Double(a[2])!) : 20
let lineHex = a.count > 3 ? UInt32(a[3], radix: 16)! : 0x1E1E26

let person = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(dir.appendingPathComponent("idle.png") as CFURL, nil)!, 0, nil)!
let W = person.width, H = person.height
var alpha = [UInt8](repeating: 0, count: W * H)
let ac = CGContext(data: &alpha, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W, space: CGColorSpaceCreateDeviceGray(),
                   bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)!
ac.draw(person, in: CGRect(x: 0, y: 0, width: W, height: H))
var x0 = W, x1 = 0, y0 = H, y1 = 0
for y in 0..<H { for x in 0..<W where alpha[y * W + x] > 20 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
let opening = CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)  // 위쪽 원점
let space = CGColorSpaceCreateDeviceRGB()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func drawBack(_ g: CGContext) {
    // window_frame.swift와 같은 실내 배경: 위는 어둡고 아래로 갈수록 조금 밝은 따뜻한 톤 + 가운데 은은한 빛
    g.saveGState(); g.clip(to: opening)
    let grad = CGGradient(colorsSpace: space, colors: [color(0x1E1B24), color(0x3A3036)] as CFArray, locations: [0, 1])!
    g.drawLinearGradient(grad, start: CGPoint(x: 0, y: opening.minY), end: CGPoint(x: 0, y: opening.maxY), options: [])
    let glow = CGGradient(colorsSpace: space, colors: [color(0xFFD9A0, 0.18), color(0xFFD9A0, 0)] as CFArray, locations: [0, 1])!
    let center = CGPoint(x: opening.midX, y: opening.minY + opening.height * 0.45)
    g.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: opening.width * 0.6, options: [])
    g.restoreGState()
}

func drawFront(_ g: CGContext) {
    g.setStrokeColor(color(lineHex)); g.setLineWidth(lineWidth); g.setLineJoin(.miter)
    g.stroke(opening.insetBy(dx: lineWidth / 2, dy: lineWidth / 2))
}

for (draw, name) in [(drawBack, "frame_back.png"), (drawFront, "frame_front.png")] {
    let g = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: CGFloat(H)); g.scaleBy(x: 1, y: -1)  // 위쪽 원점
    draw(g)
    let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, g.makeImage()!, nil); CGImageDestinationFinalize(d)
}
print("opening", opening)
