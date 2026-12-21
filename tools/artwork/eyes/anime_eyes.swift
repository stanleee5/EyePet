import AppKit
import ImageIO
import UniformTypeIdentifiers
// 정면 애니메이션 그림의 눈을 앱이 직접 굴릴 수 있게 만든다.
// 사용법: swiftc -O anime_eyes.swift -o anime_eyes && ./anime_eyes <캐릭터 idle.png> <출력 폴더> <설정.json>
// 설정.json: {"eyes": [{"x0": 눈 왼쪽 끝, "x1": 오른쪽 끝, "cx": 홍채 중심 x, "cy": 홍채 중심 y, "r": 홍채 반지름}, ...],
//             "rangeX": 좌우로 움직일 거리, "rangeY": 위아래로 움직일 거리}
// 출력: eyes_base.png(홍채를 지우고 흰자로 채움), eyes_mask.png(눈 안쪽), closed.png(감은 눈), eyes.json
// 방법: 홍채 양옆 열에서 흰자 범위(위·아래)를 찾고, 홍채가 있는 열은 양옆 값을 이어서 눈 안쪽을 정한다.

struct EyeSpec: Decodable { let x0: Int, x1: Int, cx: Double, cy: Double, r: Double }
struct Spec: Decodable { let eyes: [EyeSpec]; let rangeX: Double; let rangeY: Double }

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
func rgb(_ x: Int, _ y: Int) -> RGB { let i = (y * W + x) * 4; return (Double(px[i]), Double(px[i+1]), Double(px[i+2])) }
func mx(_ c: RGB) -> Double { max(c.r, c.g, c.b) }
func mn(_ c: RGB) -> Double { min(c.r, c.g, c.b) }
// 흰자: 밝고 따뜻한 기운이 거의 없는 색 (아주 하얀 피부와 구분하려고 빨강-파랑 차이를 제한)
func isSclera(_ x: Int, _ y: Int) -> Bool { let c = rgb(x, y); return mn(c) > 140 && mx(c) - mn(c) < 50 && c.r - c.b < 25 }
func isDark(_ x: Int, _ y: Int) -> Bool { mx(rgb(x, y)) < 90 }
// 피부: 밝고 따뜻한 색 (아주 하얀 피부도 포함, 빨간 아이라인 같은 진한 색은 제외)
func isSkin(_ x: Int, _ y: Int) -> Bool {
    let c = rgb(x, y)
    return (c.r + c.g + c.b) / 3 > 175 && c.r >= c.g && c.g >= c.b - 5 && c.r - c.b > 12 && c.r - c.b < 100
}
func average(_ cs: [RGB]) -> RGB {
    guard !cs.isEmpty else { return (0, 0, 0) }
    return (cs.map(\.r).reduce(0, +) / Double(cs.count), cs.map(\.g).reduce(0, +) / Double(cs.count), cs.map(\.b).reduce(0, +) / Double(cs.count))
}
func mix(_ p: RGB, _ q: RGB, _ t: Double) -> RGB { (p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t) }
func hex(_ c: RGB) -> String { String(format: "#%02X%02X%02X", Int(c.r), Int(c.g), Int(c.b)) }

struct Opening { var top: [Int: Int] = [:], bottom: [Int: Int] = [:] }

func findOpening(_ e: EyeSpec) -> Opening {
    var o = Opening()
    let irisLo = Int(e.cx - e.r - 1), irisHi = Int(e.cx + e.r + 1)
    let yA = Int(e.cy - e.r - 12), yB = Int(e.cy + e.r + 12)
    for x in e.x0...e.x1 where x < irisLo || x > irisHi {
        var best = (start: 0, end: -1), start = -1
        for y in yA...(yB + 1) {
            if y <= yB && isSclera(x, y) { if start < 0 { start = y } }
            else if start >= 0 { if y - 1 - start > best.end - best.start { best = (start, y - 1) }; start = -1 }
        }
        if best.end - best.start >= 2 { o.top[x] = best.start; o.bottom[x] = best.end }
    }
    // 흰자가 없는 열(홍채 등)은 흰자 경계에 맞춘 포물선으로 채운다. 눈꺼풀은 아치 모양이라 양옆을 직선으로 이으면
    // 가운데 위쪽이 덜 덮여 원래 홍채가 띠처럼 남는다.
    let found = o.top.keys.sorted()
    guard let first = found.first, let last = found.last, found.count >= 4 else { return o }
    func fitParabola(_ ys: [Int: Int]) -> (Double) -> Double {
        // 최소제곱 y = a x^2 + b x + c (x는 가운데 기준으로 옮겨서 수치 안정)
        let mid = Double(first + last) / 2
        var s0 = 0.0, s1 = 0.0, s2 = 0.0, s3 = 0.0, s4 = 0.0, t0 = 0.0, t1 = 0.0, t2 = 0.0
        for x in found {
            let u = Double(x) - mid, y = Double(ys[x]!)
            s0 += 1; s1 += u; s2 += u * u; s3 += u * u * u; s4 += u * u * u * u
            t0 += y; t1 += u * y; t2 += u * u * y
        }
        // [s4 s3 s2; s3 s2 s1; s2 s1 s0] [a b c] = [t2 t1 t0]
        func det(_ m: [[Double]]) -> Double {
            m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
                + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
        }
        let m = [[s4, s3, s2], [s3, s2, s1], [s2, s1, s0]]
        let d = det(m)
        let a = det([[t2, s3, s2], [t1, s2, s1], [t0, s1, s0]]) / d
        let b = det([[s4, t2, s2], [s3, t1, s1], [s2, t0, s0]]) / d
        let c = det([[s4, s3, t2], [s3, s2, t1], [s2, s1, t0]]) / d
        return { x in let u = x - mid; return a * u * u + b * u + c }
    }
    // 아래쪽은 아몬드 모양이라 포물선이 아래 눈꺼풀을 뚫고 내려가므로, 위쪽만 포물선을 쓰고 아래쪽은 양옆을 잇는다.
    let topFit = fitParabola(o.top)
    for x in first...last where o.top[x] == nil {
        guard let l = found.last(where: { $0 < x }), let r = found.first(where: { $0 > x }) else { continue }
        // 홍채 가장자리 번짐 때문에 바로 옆 열은 흰자가 늦게 시작하므로, 양옆 8열 중 가장 넓은 범위를 기준으로
        let leftCols = found.filter { $0 <= l && $0 > l - 8 }, rightCols = found.filter { $0 >= r && $0 < r + 8 }
        let topL = leftCols.map { o.top[$0]! }.min()!, topR = rightCols.map { o.top[$0]! }.min()!
        let botL = leftCols.map { o.bottom[$0]! }.max()!, botR = rightCols.map { o.bottom[$0]! }.max()!
        let t = Double(x - l) / Double(r - l)
        let linearTop = Double(topL) + Double(topR - topL) * t
        let radius = spec.eyes.first { Double(x) >= $0.cx - $0.r - 2 && Double(x) <= $0.cx + $0.r + 2 }?.r ?? 0
        // 포물선이 이상하게 높이 올라가지 않도록 직선보다 홍채 반지름의 절반 이상은 올라가지 않게
        o.top[x] = Int(min(linearTop, max(topFit(Double(x)), linearTop - radius * 0.5)).rounded(.down))
        o.bottom[x] = Int((Double(botL) + Double(botR - botL) * t).rounded(.up))
    }
    // 속눈썹 줄 때문에 몇 열만 흰자가 늦게 시작/일찍 끝나면 원래 그림이 세로 줄로 남으므로, 주변 7열의 중앙값으로 고르게
    let xs = o.top.keys.sorted()
    var smooth = o
    for x in xs {
        let window = xs.filter { abs($0 - x) <= 3 }
        let tops = window.map { o.top[$0]! }.sorted(), bottoms = window.map { o.bottom[$0]! }.sorted()
        smooth.top[x] = min(o.top[x]!, tops[tops.count / 2])
        smooth.bottom[x] = max(o.bottom[x]!, bottoms[bottoms.count / 2])
    }
    return smooth
}

let openings = spec.eyes.map(findOpening)
if ProcessInfo.processInfo.environment["EYES_DEBUG"] != nil {
    for o in openings { print(o.top.keys.sorted().map { "\($0):\(o.top[$0]!)-\(o.bottom[$0]!)" }.joined(separator: " ")) }
}

// 색 샘플링
var irisTop: [RGB] = [], irisBottom: [RGB] = []
var shadeSamples: [RGB] = [], whiteSamples: [RGB] = [], irisSamples: [RGB] = [], ringSamples: [RGB] = [], pupilSamples: [RGB] = [],
    lidSamples: [RGB] = [], skinSamples: [RGB] = []
for (e, o) in zip(spec.eyes, openings) {
    for (x, top) in o.top {
        let bottom = o.bottom[x]!
        for y in top...bottom where isSclera(x, y) && abs(Double(x) - e.cx) > e.r + 2 {
            let t = Double(y - top) / Double(max(1, bottom - top))
            if t < 0.3 { shadeSamples.append(rgb(x, y)) } else if t > 0.5 { whiteSamples.append(rgb(x, y)) }
        }
        for y in max(0, top - 6)..<top where isDark(x, y) { lidSamples.append(rgb(x, y)) }
    }
    for y in Int(e.cy - e.r)...Int(e.cy + e.r) { for x in Int(e.cx - e.r)...Int(e.cx + e.r) {
        guard let top = o.top[x], let bottom = o.bottom[x], y >= top, y <= bottom else { continue }
        let d = hypot(Double(x) - e.cx, Double(y) - e.cy) / e.r
        let c = rgb(x, y)
        if d < 0.3 && isDark(x, y) { pupilSamples.append(c) }
        else if d > 0.4 && d < 0.75 && !isDark(x, y) && !isSclera(x, y) {
            irisSamples.append(c)
            if Double(y) < e.cy - e.r * 0.3 { irisTop.append(c) } else if Double(y) > e.cy + e.r * 0.3 { irisBottom.append(c) }
        }
        else if d > 0.85 && d < 1.0 && isDark(x, y) { ringSamples.append(c) }
    }}
    let bottomAtCenter = o.bottom[Int(e.cx)] ?? Int(e.cy + e.r)
    for y in (bottomAtCenter + 10)...(bottomAtCenter + 40) { for x in Int(e.cx - 4)...Int(e.cx + 4) where isSkin(x, y) { skinSamples.append(rgb(x, y)) } }
}
let shade = average(shadeSamples), white = average(whiteSamples), lid = average(lidSamples), skin = average(skinSamples)
/// 평균을 내면 색이 탁해지므로 채도를 조금 올린다
func saturate(_ c: RGB, _ amount: Double) -> RGB {
    let gray = (c.r + c.g + c.b) / 3
    func f(_ v: Double) -> Double { min(255, max(0, gray + (v - gray) * amount)) }
    return (f(c.r), f(c.g), f(c.b))
}
let iris = saturate(average(irisSamples), 1.5), ring = ringSamples.isEmpty ? mix(iris, (0, 0, 0), 0.6) : average(ringSamples)
let pupil = pupilSamples.isEmpty ? mix(iris, (0, 0, 0), 0.75) : average(pupilSamples)
print("shade", hex(shade), "white", hex(white), "lid", hex(lid), "skin", hex(skin), "iris", hex(iris), "ring", hex(ring), "pupil", hex(pupil))

func put(_ buf: inout [UInt8], _ x: Int, _ y: Int, _ c: RGB, alpha: Double = 1) {
    let i = (y * W + x) * 4
    buf[i] = UInt8(c.r * alpha); buf[i+1] = UInt8(c.g * alpha); buf[i+2] = UInt8(c.b * alpha); buf[i+3] = UInt8(255 * alpha)
}
func blend(_ buf: inout [UInt8], _ x: Int, _ y: Int, _ c: RGB, _ t: Double) {
    let i = (y * W + x) * 4
    let old: RGB = (Double(buf[i]), Double(buf[i+1]), Double(buf[i+2]))
    let m = mix(old, c, t)
    buf[i] = UInt8(m.r); buf[i+1] = UInt8(m.g); buf[i+2] = UInt8(m.b)
}
func save(_ buf: [UInt8], _ name: String) {
    var b = buf
    let ctx = CGContext(data: &b, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let d = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
}

// 1) eyes_base / eyes_mask: 눈 안쪽을 흰자(위쪽은 살짝 그늘)로 채움
var base = px
var mask = [UInt8](repeating: 0, count: W * H * 4)
for (e, o) in zip(spec.eyes, openings) {
    // 그늘은 눈 전체 기준 높이로 (열마다 따로 계산하면 세로 줄무늬가 생김)
    let eyeTop = o.top.values.min()!, eyeBottom = o.bottom[Int(e.cx)]!
    for (x, top) in o.top {
        let bottom = o.bottom[x]!
        for y in top...bottom {
            let t = max(0, Double(y - eyeTop)) / Double(max(1, eyeBottom - eyeTop))
            put(&base, x, y, mix(shade, white, min(1, t / 0.45)))
            put(&mask, x, y, (255, 255, 255))
        }
        // 눈 안쪽 위로 삐져나온 홍채 하이라이트 등은 눈꺼풀 색으로
        for y in max(0, top - 8)..<top where hypot(Double(x) - e.cx, Double(y) - e.cy) <= e.r + 1 && !isDark(x, y) && !isSkin(x, y) {
            put(&base, x, y, lid)
        }
    }
}
save(base, "eyes_base.png")
save(mask, "eyes_mask.png")

// 2) closed.png: 눈 전체(테두리·속눈썹 포함)를 타원으로 피부색 덮고(가장자리는 부드럽게), 가운데가 두꺼운 곡선 하나
//    (link는 이후 anime_lids.swift로 다시 만들었다: ./anime_lids <폴더> 0.6 0.55)
var closed = px
for (e, o) in zip(spec.eyes, openings) {
    let cols = o.top.keys.sorted()
    guard let xl = cols.first, let xr = cols.last else { continue }
    let cx = Int(e.cx)
    // 위·아래 눈꺼풀 선 두께: 눈 안쪽 경계에서 피부가 나올 때까지
    var lidTop = o.top[cx]! - 1
    while lidTop > o.top[cx]! - 40 && !isSkin(cx, lidTop) { lidTop -= 1 }
    var lidBottom = o.bottom[cx]! + 1
    while lidBottom < o.bottom[cx]! + 25 && !isSkin(cx, lidBottom) { lidBottom += 1 }
    let topE = Double(min(lidTop, o.top.values.min()! - (o.top[cx]! - lidTop))), bottomE = Double(lidBottom)
    let ex = Double(xl + xr) / 2, ey = (topE + bottomE) / 2
    let rx = Double(xr - xl) / 2 + 6, ry = (bottomE - topE) / 2 + 3
    let feather = 0.12
    for y in Int(ey - ry * 1.2)...Int(ey + ry * 1.2) { for x in Int(ex - rx * 1.2)...Int(ex + rx * 1.2) {
        let d = hypot((Double(x) + 0.5 - ex) / rx, (Double(y) + 0.5 - ey) / ry)
        let t = min(1, max(0, (1 + feather - d) / feather))
        if t > 0 { blend(&closed, x, y, skin, t) }
    }}
    // 감은 눈 선: 눈 양 끝(가운데 높이)을 잇고 아래로 처지게, 가운데가 두껍고 끝은 가늘게
    let height = Double(o.bottom[cx]! - o.top[cx]!)
    let midY = Double(o.top[cx]!) + height * 0.5
    let half = max(1.5, min(4.5, height * 0.05))
    let x0 = Double(xl) - 2, x1 = Double(xr) + 2
    for x in Int(x0)...Int(x1) {
        let u = (Double(x) - x0) / (x1 - x0)
        let lineY = midY + height * 0.22 * sin(.pi * u)
        let w = half * (0.35 + 0.65 * sin(.pi * u))
        for y in Int(lineY - w - 2)...Int(lineY + w + 2) {
            let coverage = min(1, max(0, (w + 0.5 - abs(Double(y) + 0.5 - lineY)) / 1.0))
            if coverage > 0 { blend(&closed, x, y, lid, coverage) }
        }
    }
}
save(closed, "closed.png")

// 3) eyes.json
// 홍채 위쪽이 진해서 샘플이 거의 없으면 테두리 색이 섞여 회색이 되므로, 그럴 땐 홍채 색을 어둡게 해서 쓴다
let topSample = saturate(average(irisTop.isEmpty ? irisSamples : irisTop), 1.3)
let gradTop = mx(topSample) - mn(topSample) < 25 ? mix(iris, ring, 0.45) : topSample
let entries = spec.eyes.map { String(format: #"    {"x": %.1f, "y": %.1f, "rangeX": %.1f, "rangeY": %.1f}"#, $0.cx, $0.cy, spec.rangeX, spec.rangeY) }
let r = spec.eyes[0].r
let json = """
{
  "base": "eyes_base.png",
  "mask": "eyes_mask.png",
  "eyes": [
\(entries.joined(separator: ",\n"))
  ],
  "irisRadius": \(String(format: "%.1f", r)),
  "irisColor": "\(hex(iris))",
  "irisRingColor": "\(hex(ring))",
  "irisGradient": ["\(hex(gradTop))", "\(hex(iris))", "\(hex(saturate(average(irisBottom.isEmpty ? irisSamples : irisBottom), 1.3)))"],
  "highlightStyle": "anime",
  "pupilRadius": \(String(format: "%.1f", r * 0.4)),
  "pupilColor": "\(hex(pupil))",
  "highlight": true
}
"""
try! json.write(to: outDir.appendingPathComponent("eyes.json"), atomically: true, encoding: .utf8)
