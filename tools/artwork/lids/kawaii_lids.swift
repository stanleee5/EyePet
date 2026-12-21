import AppKit
import ImageIO
import UniformTypeIdentifiers
// 눈이 흰자 없이 까만 동그라미뿐인 귀여운 캐릭터(예: orange-mushroom)의 감은 눈·웃는 눈을 그린다.
// sprite_eyes.swift가 만든 eyes_base.png(눈을 지운 얼굴) 위에 눈 자리마다 선을 그린다.
// 사용법: swiftc -O kawaii_lids.swift -o kawaii_lids && ./kawaii_lids <캐릭터 폴더> [선 두께 = 6]
// 입력: eyes_base.png, eyes.json(눈 중심), 반지름은 eyes.json의 pupilRadius
// 출력: closed.png (‿ 감은 눈), done.png (^ ^ 웃는 눈)
struct Eye: Decodable { let x: Double, y: Double }
struct Spec: Decodable { let eyes: [Eye]; let pupilRadius: Double }
let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let lineWidth = a.count > 2 ? Double(a[2])! : 6
let spec = try! JSONDecoder().decode(Spec.self, from: Data(contentsOf: dir.appendingPathComponent("eyes.json")))
let base = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(dir.appendingPathComponent("eyes_base.png") as CFURL, nil)!, 0, nil)!
let W = base.width, H = base.height

// sag > 0 이면 ‿ (아래로 볼록), < 0 이면 ^ (위로 볼록). 그림 좌표는 위가 0이라 CG 좌표로 뒤집는다.
func draw(_ name: String, sag: Double, dy: Double) {
    let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(base, in: CGRect(x: 0, y: 0, width: W, height: H))
    ctx.setStrokeColor(CGColor(red: 0.07, green: 0.06, blue: 0.06, alpha: 1))
    ctx.setLineWidth(lineWidth); ctx.setLineCap(.round)
    let r = spec.pupilRadius
    for e in spec.eyes {
        let cy = Double(H) - (e.y + dy)
        let half = r * 0.85
        ctx.move(to: CGPoint(x: e.x - half, y: cy + sag / 2))
        // 2차 베지어의 꼭짓점은 제어점까지 거리의 절반만 가므로 제어점을 sag만큼 두 배로
        ctx.addQuadCurve(to: CGPoint(x: e.x + half, y: cy + sag / 2), control: CGPoint(x: e.x, y: cy - sag * 1.5))
        ctx.strokePath()
    }
    let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
}
let r = spec.pupilRadius
draw("closed.png", sag: r * 0.4, dy: r * 0.15)
draw("done.png", sag: -r * 0.5, dy: 0)
print("ok")
