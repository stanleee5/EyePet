import AppKit
import ImageIO
import UniformTypeIdentifiers
// 사용법: swiftc -O window_frame.swift -o window_frame && ./window_frame <배경 제거된 인물.png> <출력 폴더> [창 안쪽에 보일 높이(px)]
// 잘린 인물 이미지를 "창문 안에서 내다보는" 모습으로: 어두운 실내 배경 + 나무 창틀 + 아래 창턱(잘린 부분을 가림).
// 창틀을 단색 선 테두리로 바꾸려면 이후 line_frame.swift를 돌린다.
// 앱이 창문은 고정하고 인물만 움직일 수 있도록 같은 크기의 세 장으로 나눠 저장한다:
//   frame_back.png (실내 배경 = 인물이 보이는 영역), idle.png (인물), frame_front.png (창틀·창턱·안쪽 그림자)
let a = CommandLine.arguments
let s = CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!
let person = CGImageSourceCreateImageAtIndex(s, 0, nil)!
let pw = CGFloat(person.width), ph = CGFloat(person.height)
let visibleH = a.count > 3 ? CGFloat(Double(a[3])!) : ph * 0.88  // 창턱 아래로 가려지는 부분 제외

let frame: CGFloat = pw * 0.025         // 창틀 두께 (알아볼 수 있을 정도로만 얇게)
let sillH: CGFloat = pw * 0.04          // 창턱 두께
let sillOver: CGFloat = pw * 0.015      // 창턱이 창틀보다 튀어나온 길이
let W = (pw + frame * 2 + sillOver * 2).rounded()
let H = (frame + visibleH + sillH).rounded()
let opening = CGRect(x: sillOver + frame, y: frame, width: pw, height: visibleH)  // 위쪽 원점
let space = CGColorSpaceCreateDeviceRGB()

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}

func linear(_ g: CGContext, _ rect: CGRect, _ c1: CGColor, _ c2: CGColor, vertical: Bool = true) {
    g.saveGState(); g.clip(to: rect)
    let grad = CGGradient(colorsSpace: space, colors: [c1, c2] as CFArray, locations: [0, 1])!
    g.drawLinearGradient(grad, start: CGPoint(x: rect.minX, y: rect.minY),
                         end: vertical ? CGPoint(x: rect.minX, y: rect.maxY) : CGPoint(x: rect.maxX, y: rect.minY), options: [])
    g.restoreGState()
}

func drawBack(_ g: CGContext) {
    // 실내 배경: 위는 어둡고 아래로 갈수록 조금 밝은 따뜻한 톤 + 가운데 은은한 빛
    linear(g, opening, color(0x1E1B24), color(0x3A3036))
    g.saveGState(); g.clip(to: opening)
    let glow = CGGradient(colorsSpace: space, colors: [color(0xFFD9A0, 0.18), color(0xFFD9A0, 0)] as CFArray, locations: [0, 1])!
    let center = CGPoint(x: opening.midX, y: opening.minY + opening.height * 0.45)
    g.drawRadialGradient(glow, startCenter: center, startRadius: 0, endCenter: center, endRadius: opening.width * 0.6, options: [])
    g.restoreGState()
}

func drawPerson(_ g: CGContext) {
    // 창턱 아래까지 이어지게 그려서, 앱에서 살짝 위로 움직여도 잘린 아래쪽이 보이지 않게
    g.saveGState()
    g.translateBy(x: opening.minX, y: opening.minY + ph); g.scaleBy(x: 1, y: -1)
    g.draw(person, in: CGRect(x: 0, y: 0, width: pw, height: ph))
    g.restoreGState()
}

func drawFront(_ g: CGContext) {
    // 창틀 안쪽 그림자 (깊이감)
    let shade = pw * 0.03
    g.saveGState(); g.clip(to: opening)
    linear(g, CGRect(x: opening.minX, y: opening.minY, width: opening.width, height: shade), color(0x000000, 0.55), color(0x000000, 0))
    linear(g, CGRect(x: opening.minX, y: opening.minY, width: shade, height: opening.height), color(0x000000, 0.45), color(0x000000, 0), vertical: false)
    linear(g, CGRect(x: opening.maxX - shade, y: opening.minY, width: shade, height: opening.height), color(0x000000, 0), color(0x000000, 0.45), vertical: false)
    g.restoreGState()

    // 나무 창틀 (위·왼·오른쪽)
    let outer = CGRect(x: sillOver, y: 0, width: pw + frame * 2, height: frame + visibleH)
    let wood = CGMutablePath(); wood.addRect(outer); wood.addRect(opening)
    g.saveGState(); g.addPath(wood); g.clip(using: .evenOdd)
    linear(g, outer, color(0x8A5A3B), color(0x6E4529), vertical: false)
    g.setStrokeColor(color(0x4A2E1B, 0.25)); g.setLineWidth(frame * 0.03)  // 나뭇결
    for k in stride(from: frame * 0.3, to: frame, by: frame * 0.35) {
        g.stroke(CGRect(x: outer.minX + k, y: outer.minY + k, width: outer.width - 2 * k, height: outer.height + frame))
    }
    g.restoreGState()
    g.setStrokeColor(color(0x3B2414)); g.setLineWidth(frame * 0.08)
    g.stroke(outer.insetBy(dx: frame * 0.04, dy: frame * 0.04))
    g.setStrokeColor(color(0x2A190E)); g.setLineWidth(frame * 0.1)
    g.stroke(opening)
    g.setStrokeColor(color(0xC08A5E, 0.6)); g.setLineWidth(frame * 0.06)  // 위쪽 하이라이트
    g.move(to: CGPoint(x: outer.minX + frame * 0.1, y: frame * 0.12)); g.addLine(to: CGPoint(x: outer.maxX - frame * 0.1, y: frame * 0.12)); g.strokePath()

    // 창턱: 윗면(밝게) + 앞면
    let sill = CGRect(x: 0, y: frame + visibleH, width: W, height: sillH)
    let top = CGRect(x: sill.minX, y: sill.minY, width: sill.width, height: sillH * 0.38)
    let front = CGRect(x: sill.minX, y: top.maxY, width: sill.width, height: sillH - top.height)
    linear(g, top, color(0xB07A50), color(0x95623D))
    linear(g, front, color(0x7A4C2E), color(0x5A3720))
    g.setStrokeColor(color(0x2A190E)); g.setLineWidth(frame * 0.08)
    g.stroke(sill.insetBy(dx: frame * 0.04, dy: frame * 0.04))
    g.setStrokeColor(color(0x2A190E, 0.7)); g.setLineWidth(frame * 0.05)
    g.move(to: CGPoint(x: sill.minX, y: top.maxY)); g.addLine(to: CGPoint(x: sill.maxX, y: top.maxY)); g.strokePath()
}

let outDir = URL(fileURLWithPath: a[2])
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
for (draw, name) in [(drawBack, "frame_back.png"), (drawPerson, "idle.png"), (drawFront, "frame_front.png")] {
    let g = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    g.translateBy(x: 0, y: H); g.scaleBy(x: 1, y: -1)  // 위쪽 원점
    draw(g)
    let img = g.makeImage()!
    let d = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, img, nil); CGImageDestinationFinalize(d)
    print(name, img.width, img.height)
}
