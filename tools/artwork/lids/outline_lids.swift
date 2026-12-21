import AppKit
import ImageIO
import UniformTypeIdentifiers
// 굵은 외곽선으로 눈 테두리(아몬드 모양)가 그려진 단색 만화 그림(예: pepe-bookers)의 감은 눈.
// 눈 테두리 선은 그대로 두고(눈두덩 윤곽), 흰자만 피부색으로 메운 뒤 위·아래 눈꺼풀이 맞닿는 선을 아래쪽에 그린다.
// 사용법: swiftc -O outline_lids.swift -o outline_lids && ./outline_lids <캐릭터 폴더> <피부 x> <피부 y> [맞닿는 선 높이 0~1 = 0.7] [선 두께 = 6]
// 입력: eyes_base.png(눈동자를 지운 얼굴), eyes_mask.png(흰자 영역) — 둘 다 sprite_eyes.swift가 만든 것  출력: closed.png
let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let skinAt = (Int(a[2])!, Int(a[3])!)
let creaseAt = a.count > 4 ? Double(a[4])! : 0.7
let lineWidth = a.count > 5 ? Double(a[5])! : 6

func load(_ name: String) -> (px: [UInt8], w: Int, h: Int) {
    let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(dir.appendingPathComponent(name) as CFURL, nil)!, 0, nil)!
    var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
    let ctx = CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    return (px, img.width, img.height)
}
var (px, W, H) = load("eyes_base.png")
let maskPx = load("eyes_mask.png").px
func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
func lum(_ i: Int) -> Double { (Double(px[i*4]) + Double(px[i*4+1]) + Double(px[i*4+2])) / 3 }
func chroma(_ i: Int) -> Int { max(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) - min(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) }
let skin = (0..<3).map { Double(px[idx(skinAt.0, skinAt.1)*4+$0]) }
let ink = [15.0, 15, 15]

// 눈마다 마스크 연결 영역
var eyes: [Set<Int>] = [], seen = Set<Int>()
for s in 0..<(W * H) where maskPx[s*4+3] > 128 && !seen.contains(s) {
    var comp = Set<Int>(), st = [s]
    while let i = st.popLast() {
        guard maskPx[i*4+3] > 128, !comp.contains(i) else { continue }
        comp.insert(i); st += [i - 1, i + 1, i - W, i + W]
    }
    seen.formUnion(comp)
    if comp.count > 50 { eyes.append(comp) }
}

let ctxOut = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
var creases: [[CGPoint]] = []
for eye in eyes {
    // 흰자 + 테두리 선과 섞인 회색(3px 이내, 무채색이고 선 안쪽보다 밝은 것)
    var area = eye
    for _ in 0..<3 { for i in area { for j in [i - 1, i + 1, i - W, i + W] where !area.contains(j) && chroma(j) < 30 && lum(j) > 40 { area.insert(j) } } }
    for i in area {
        // 흰색 ↔ 선 색 섞임 비율을 그대로 피부 ↔ 선 섞임으로 바꾼다 (테두리 안쪽 경계가 부드럽게)
        let t = min(1, max(0, (lum(i) - ink[0]) / (250 - ink[0])))
        for k in 0..<3 { px[i*4+k] = UInt8((skin[k] * t + ink[k] * (1 - t)).rounded()) }
    }
    // 맞닿는 선: 열마다 흰자 위·아래 끝 사이 creaseAt 높이, 15열 평균으로 매끈하게
    var top: [Int: Int] = [:], bot: [Int: Int] = [:]
    for i in eye { let x = i % W, y = i / W; top[x] = min(top[x] ?? y, y); bot[x] = max(bot[x] ?? y, y) }
    let xs = top.keys.sorted()
    var raw: [Int: Double] = [:]
    for x in xs { raw[x] = Double(top[x]!) + Double(bot[x]! - top[x]!) * creaseAt }
    // 눈꼬리까지 이어서 테두리 선과 만나게 (맨 끝 1%는 테두리 선 안이라 뺀다)
    let n = xs.count, m = Int(Double(n) * 0.01)
    var pts: [CGPoint] = []
    for k in stride(from: m, to: n - m, by: 2) {
        let x = xs[k]
        let ys = (-7...7).compactMap { raw[x + $0] }
        pts.append(CGPoint(x: Double(x) + 0.5, y: Double(H) - ys.reduce(0, +) / Double(ys.count)))
    }
    creases.append(pts)
}
var buf = px
let base = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
ctxOut.draw(base, in: CGRect(x: 0, y: 0, width: W, height: H))
ctxOut.setStrokeColor(CGColor(red: ink[0] / 255, green: ink[1] / 255, blue: ink[2] / 255, alpha: 1))
ctxOut.setLineWidth(lineWidth); ctxOut.setLineCap(.round); ctxOut.setLineJoin(.round)
for pts in creases where pts.count > 1 {
    ctxOut.move(to: pts[0]); for p in pts.dropFirst() { ctxOut.addLine(to: p) }
    ctxOut.strokePath()
}
let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent("closed.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctxOut.makeImage()!, nil); CGImageDestinationFinalize(d)
print("eyes", eyes.count, "skin", skin)
