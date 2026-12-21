import AppKit
import ImageIO
import UniformTypeIdentifiers
// 심슨처럼 흰 눈 + 점 눈동자인 그림의 눈을 앱이 직접 굴릴 수 있게 만든다 (make_homer.swift를 일반화한 것).
// 사용법: swiftc -O cartoon_eyes.swift -o cartoon_eyes && ./cartoon_eyes <배경 제거된 png> <출력 폴더> <설정.json>
// 설정.json: {"eyes": [{"seed": [흰자 안 아무 점 x, y], "pupil": [눈동자 중심 x, y]}, ...],
//             "pupilRadius": 눈동자 반지름, "skinAt": [피부색을 뽑을 점 x, y], "hairMaxY": 이 높이 위쪽의 갇힌 흰 영역은 배경으로,
//             "rangeY": 위아래로 움직일 거리}
// 출력: idle.png(머리카락 사이 흰 영역 제거), eyes_base.png(눈동자를 주변 흰자로 메움), eyes_mask.png, eyes.json,
//       closed.png(감은 눈 ‿), done.png(웃는 눈 ^) — 위 선이 남는 간단한 버전이라, 이후 lid_eyes.swift(slide)로 다시 만든다

struct EyeSpec: Decodable { let seed: [Int]; let pupil: [Double] }
struct Spec: Decodable { let eyes: [EyeSpec]; let pupilRadius: Double; let skinAt: [Int]; let hairMaxY: Int; let rangeY: Double }

let a = CommandLine.arguments
let spec = try! JSONDecoder().decode(Spec.self, from: Data(contentsOf: URL(fileURLWithPath: a[3])))
let outDir = URL(fileURLWithPath: a[2])
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
let src = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!, 0, nil)!
let W = src.width, H = src.height
var px = [UInt8](repeating: 0, count: W * H * 4)
let c0 = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c0.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))

typealias RGB = (r: Double, g: Double, b: Double)
func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
func rgb(_ i: Int) -> RGB { (Double(px[i*4]), Double(px[i*4+1]), Double(px[i*4+2])) }
func alpha(_ i: Int) -> UInt8 { px[i*4+3] }
func mn(_ c: RGB) -> Double { min(c.r, c.g, c.b) }
func mx(_ c: RGB) -> Double { max(c.r, c.g, c.b) }
func put(_ buf: inout [UInt8], _ i: Int, _ c: RGB) {
    buf[i*4] = UInt8(c.r); buf[i*4+1] = UInt8(c.g); buf[i*4+2] = UInt8(c.b); buf[i*4+3] = 255
}
func average(_ cs: [RGB]) -> RGB {
    (cs.map(\.r).reduce(0, +) / Double(cs.count), cs.map(\.g).reduce(0, +) / Double(cs.count), cs.map(\.b).reduce(0, +) / Double(cs.count))
}
func mix(_ p: RGB, _ q: RGB, _ t: Double) -> RGB { (p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t) }
func hex(_ c: RGB) -> String { String(format: "#%02X%02X%02X", Int(c.r), Int(c.g), Int(c.b)) }

func flood(_ start: Int, _ ok: (Int) -> Bool) -> Set<Int> {
    var seen = Set<Int>(), stack = [start]
    while let i = stack.popLast() {
        guard !seen.contains(i), ok(i) else { continue }
        seen.insert(i)
        let x = i % W, y = i / W
        if x > 0 { stack.append(i - 1) }; if x < W - 1 { stack.append(i + 1) }
        if y > 0 { stack.append(i - W) }; if y < H - 1 { stack.append(i + W) }
    }
    return seen
}
func save(_ buf: [UInt8], _ name: String) {
    var b = buf
    let ctx = CGContext(data: &b, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let d = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
}

// 1) 머리카락 가닥 사이에 갇힌 흰 영역(위쪽)은 배경: 투명하게, 둘레 2px의 밝은 회색 번짐은 반투명 검정으로
func isWhite(_ i: Int) -> Bool { alpha(i) > 200 && mn(rgb(i)) > 225 }
var labeled = Set<Int>(), removed = Set<Int>()
for y in 0..<min(H, spec.hairMaxY) { for x in 0..<W {  // 시작점은 hairMaxY 위쪽에서만
    let i = idx(x, y)
    guard !labeled.contains(i), isWhite(i) else { continue }
    let comp = flood(i, isWhite)
    labeled.formUnion(comp)
    // 머리카락 아래쪽 흰 영역은 머리 뒤로 조금 내려가므로, 크기가 작고 위쪽에 있으면 배경으로 본다
    let maxY = comp.map { $0 / W }.max()!
    if maxY < spec.hairMaxY + 40 && comp.count < 20000 { removed.formUnion(comp) }
}}
for i in removed { px[i*4] = 0; px[i*4+1] = 0; px[i*4+2] = 0; px[i*4+3] = 0 }
var ring = removed
for _ in 0..<2 {
    var next = ring
    for i in ring { for j in [i - 1, i + 1, i - W, i + W] where j >= 0 && j < W * H && !ring.contains(j) && alpha(j) > 0 {
        let c = rgb(j)
        guard mn(c) > 90, mx(c) - mn(c) < 35 else { continue }
        let a = (255 - mn(c)) / 255  // 흰 배경과 검은 선의 혼합으로 보고 분리
        px[j*4] = UInt8(max(0, c.r - (1 - a) * 255)); px[j*4+1] = UInt8(max(0, c.g - (1 - a) * 255))
        px[j*4+2] = UInt8(max(0, c.b - (1 - a) * 255)); px[j*4+3] = UInt8(a * 255)
        next.insert(j)
    }}
    ring = next
}
print("hair gaps removed:", removed.count)
save(px, "idle.png")

// 2) 눈: 흰자 영역 + 눈동자(와 둘레 번짐) 영역
struct Eye { var white: Set<Int>; var pupilArea: Set<Int>; var x0, x1, y0, y1: Int; var pupil: (Double, Double) }
let r = spec.pupilRadius
var eyes: [Eye] = []
var pupilSamples: [RGB] = [], inkSamples: [RGB] = []
for e in spec.eyes {
    let white = flood(idx(e.seed[0], e.seed[1])) { i in alpha(i) > 200 && mn(rgb(i)) > 150 && mx(rgb(i)) - mn(rgb(i)) < 40 }
    var area = Set<Int>()
    for y in Int(e.pupil[1] - r - 4)...Int(e.pupil[1] + r + 4) { for x in Int(e.pupil[0] - r - 4)...Int(e.pupil[0] + r + 4) {
        let d = hypot(Double(x) + 0.5 - e.pupil[0], Double(y) + 0.5 - e.pupil[1])
        let i = idx(x, y)
        if d <= r + 2.5 && !white.contains(i) { area.insert(i) }
        if d <= r + 4 && white.contains(i) { area.insert(i) }  // 흰자로 분류된 회색 번짐도
        if d <= r * 0.6 { pupilSamples.append(rgb(i)) }
    }}
    let xs = white.map { $0 % W }, ys = white.map { $0 / W }
    eyes.append(Eye(white: white, pupilArea: area, x0: xs.min()!, x1: xs.max()!, y0: ys.min()!, y1: ys.max()!, pupil: (e.pupil[0], e.pupil[1])))
    print("eye white px", white.count, "bbox", xs.min()!, ys.min()!, xs.max()!, ys.max()!)
}
let skinIdx = idx(spec.skinAt[0], spec.skinAt[1])
let skin = average((0..<25).map { k in rgb(skinIdx + (k % 5 - 2) + (k / 5 - 2) * W) })
for e in eyes { for y in (e.y0 - 4)..<e.y0 { let c = rgb(idx((e.x0 + e.x1) / 2, y)); if mx(c) < 80 { inkSamples.append(c) } } }
let ink = inkSamples.isEmpty ? (25, 25, 25) : average(inkSamples)

// eyes_base: 눈동자 자리를 바로 바깥 흰자의 평균색으로 메운다 (흰자 그늘은 그대로)
var base = px
var mask = [UInt8](repeating: 0, count: W * H * 4)
for e in eyes {
    var around: [RGB] = []
    for i in e.white {
        let d = hypot(Double(i % W) + 0.5 - e.pupil.0, Double(i / W) + 0.5 - e.pupil.1)
        if d > r + 5 && d < r + 9 { around.append(rgb(i)) }
    }
    let fill = around.isEmpty ? (255, 255, 255) : average(around)
    for i in e.pupilArea { put(&base, i, fill) }
    _ = 0
    for i in e.white.union(e.pupilArea) { put(&mask, i, (255, 255, 255)) }
}
save(base, "eyes_base.png")
save(mask, "eyes_mask.png")

// closed / done: 눈 안쪽을 피부색으로 덮고 곡선 하나 (‿ 감은 눈, ^ 웃는 눈)
func lids(happy: Bool) -> [UInt8] {
    var img = px
    for e in eyes {
        let inside = e.white.union(e.pupilArea)
        for i in inside { put(&img, i, skin) }
        // 흰자와 외곽선 사이 번짐(밝은 회색)도 피부로
        for i in inside { for j in [i - 1, i + 1, i - W, i + W, i - W - 1, i - W + 1, i + W - 1, i + W + 1] where !inside.contains(j) {
            let c = rgb(j)
            if mn(c) > 110 && mx(c) - mn(c) < 40 { put(&img, j, skin) }
        }}
        let h = Double(e.y1 - e.y0), w = Double(e.x1 - e.x0)
        let half = max(1.2, min(2.5, h * 0.04))
        for x in e.x0...e.x1 {
            let u = (Double(x) - Double(e.x0)) / w
            guard u > 0.08 && u < 0.92 else { continue }
            let lineY = happy ? Double(e.y0) + h * 0.65 - h * 0.3 * sin(.pi * u)
                              : Double(e.y0) + h * 0.45 + h * 0.2 * sin(.pi * u)
            for y in Int(lineY - half - 2)...Int(lineY + half + 2) {
                let i = idx(x, y)
                guard e.white.contains(i) || e.pupilArea.contains(i) else { continue }
                let coverage = min(1, max(0, (half + 0.5 - abs(Double(y) + 0.5 - lineY)) / 0.8))
                if coverage > 0 { put(&img, i, mix(skin, ink, coverage)) }
            }
        }
    }
    return img
}
save(lids(happy: false), "closed.png")
save(lids(happy: true), "done.png")

// eyes.json
let entries = eyes.map { e in
    String(format: #"    {"x": %.1f, "y": %.1f, "rangeX": %.1f, "rangeY": %.1f}"#,
           e.pupil.0, e.pupil.1, Double(e.x1 - e.x0) * 0.25, spec.rangeY)
}
let json = """
{
  "base": "eyes_base.png",
  "mask": "eyes_mask.png",
  "eyes": [
\(entries.joined(separator: ",\n"))
  ],
  "pupilRadius": \(String(format: "%.1f", r)),
  "pupilColor": "\(hex(average(pupilSamples)))",
  "highlight": false
}
"""
try! json.write(to: outDir.appendingPathComponent("eyes.json"), atomically: true, encoding: .utf8)
print("skin", hex(skin), "ink", hex(ink), "pupil", hex(average(pupilSamples)))
