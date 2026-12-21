import AppKit
import ImageIO
import UniformTypeIdentifiers
// 애니 스타일 눈(anime_eyes.swift로 만든 캐릭터)의 감은 눈을 다시 만든다.
// anime_eyes의 closed.png는 눈 전체를 단색 타원으로 덮어서 경계가 보이고 속눈썹 끝·눈썹이 잘려 보인다. 여기서는
//   1) 눈동자가 움직이는 영역(eyes_mask)에서 위아래로 "피부가 아닌" 픽셀(흰자·홍채·속눈썹)을 따라가 눈 전체를 찾고,
//      그 부분만 지운 뒤 둘레 피부에서 안쪽으로 번지듯 채워 음영을 잇는다.
//   2) 원래 위 속눈썹의 색·두께로, 아래로 내려온 ‿ 곡선을 양 끝이 가늘어지게 그린다.
// 사용법: swiftc -O anime_lids.swift -o anime_lids && ./anime_lids <캐릭터 폴더> [감은 선 높이 0~1 = 0.6] [선 두께 배율 = 0.7] [피부 x y]
//   피부 x y: 사람 피부색이 아닌 캐릭터(예: 초록 개구리)는 피부 위치를 주면 그 색과 색조가 같은 곳을 피부로 본다.
// 입력: idle.png, eyes_mask.png  출력: closed.png

let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let drop = a.count > 2 ? Double(a[2])! : 0.6
let thin = a.count > 3 ? Double(a[3])! : 0.7
let skinAt: (Int, Int)? = a.count > 5 ? (Int(a[4])!, Int(a[5])!) : nil

func load(_ name: String) -> (px: [UInt8], w: Int, h: Int) {
    let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(dir.appendingPathComponent(name) as CFURL, nil)!, 0, nil)!
    var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
    let ctx = CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    return (px, img.width, img.height)
}
let (px, W, H) = load("idle.png")
let maskPx = load("eyes_mask.png").px

typealias RGB = (r: Double, g: Double, b: Double)
func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
func rgb(_ i: Int) -> RGB { (Double(px[i*4]), Double(px[i*4+1]), Double(px[i*4+2])) }
func lum(_ c: RGB) -> Double { 0.3 * c.r + 0.59 * c.g + 0.11 * c.b }
func mix(_ p: RGB, _ q: RGB, _ t: Double) -> RGB { (p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t) }

// 눈마다 마스크 연결 영역
var inMask = Set<Int>()
for i in 0..<(W * H) where maskPx[i*4+3] > 128 { inMask.insert(i) }
var eyes: [Set<Int>] = [], seen = Set<Int>()
for s in inMask.sorted() where !seen.contains(s) {
    var comp = Set<Int>(), stack = [s]
    while let i = stack.popLast() {
        guard inMask.contains(i), !comp.contains(i) else { continue }
        comp.insert(i)
        stack += [i - 1, i + 1, i - W, i + W]
    }
    seen.formUnion(comp)
    if comp.count > 50 { eyes.append(comp) }
}

var img = px.map { Double($0) }
func put(_ i: Int, _ c: RGB) { img[i*4] = c.r; img[i*4+1] = c.g; img[i*4+2] = c.b }
func cur(_ i: Int) -> RGB { (img[i*4], img[i*4+1], img[i*4+2]) }

/// 피부: 붉은 기가 있고(r > g > b) 파랑이 너무 낮지 않고(눈썹·머리카락 제외) 밝은 색
func chromaticity(_ c: RGB) -> (Double, Double) { let s = max(1, c.r + c.g + c.b); return (c.r / s, c.g / s) }
let skinRef: RGB? = skinAt.map { rgb(idx($0.0, $0.1)) }
func isSkin(_ i: Int) -> Bool {
    let c = rgb(i)
    if let ref = skinRef {
        let p = chromaticity(c), q = chromaticity(ref)
        return px[i*4+3] > 250 && abs(p.0 - q.0) < 0.07 && abs(p.1 - q.1) < 0.07 && lum(c) > lum(ref) * 0.3
    }
    return px[i*4+3] > 250 && lum(c) > 120 && c.r >= c.g && c.g >= c.b && c.b / max(1, c.r) > 0.45 && c.r - c.b > 25
}

/// 눈을 이루는 색: 어두운 속눈썹, 흰자(채도 낮고 밝음), 홍채(파랑이 빨강보다 강함). 피부·눈썹·머리카락이 아니다.
func isEyeStuff(_ i: Int) -> Bool {
    let c = rgb(i), l = lum(c)
    return l < 95 || (max(c.r, c.g, c.b) - min(c.r, c.g, c.b) < 45 && l > 150) || c.b > c.r + 10
}

for eye in eyes {
    let xs = eye.map { $0 % W }, ys = eye.map { $0 / W }
    let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
    let h = Double(y1 - y0), w = Double(x1 - x0)
    var top: [Int: Int] = [:], bot: [Int: Int] = [:]
    for i in eye { let x = i % W, y = i / W; top[x] = min(top[x] ?? y, y); bot[x] = max(bot[x] ?? y, y) }

    // 1) 열마다 눈 전체 범위: 마스크 위아래로 피부가 아닌 픽셀을 따라간다 (최대 h*0.9). 마스크 밖 양 끝 열은 가장 가까운 열 기준.
    let reach = Int(h * 0.9) + 3, side = Int(w * 0.3) + 3
    var span: [Int: (y0: Int, y1: Int)] = [:]
    for x in (x0 - side)...(x1 + side) {
        let ref = min(max(x, x0), x1)
        let mt = top[ref]!, mb = bot[ref]!
        var ya: Int, yb: Int
        if x >= x0 && x <= x1 {
            ya = mt; yb = mb
        } else {
            // 마스크 밖 양 끝(속눈썹 날개·눈꼬리): 기준 열 범위 근처에서 눈 색을 찾아 시작
            guard let s0 = ((mt - reach / 2)...(mb + 2)).first(where: { isEyeStuff(idx(x, $0)) }) else { continue }
            ya = s0; yb = s0
        }
        while ya - 1 > mt - reach && isEyeStuff(idx(x, ya - 1)) { ya -= 1 }
        while yb + 1 < mb + reach / 2 && isEyeStuff(idx(x, yb + 1)) { yb += 1 }
        // 아래 속눈썹(갈색 계열 얇은 선)과 그 번짐까지
        var extra = 0
        while extra < 4 && !isSkin(idx(x, yb + 1)) { yb += 1; extra += 1 }
        span[x] = (ya, yb)
    }
    // 양 끝은 이어진 열까지만 (떨어진 머리카락 그림자 등 제외)
    for dir in [-1, 1] {
        var x = dir < 0 ? x0 - 1 : x1 + 1, gone = false
        while abs(x - (x0 + x1) / 2) <= Int(w) / 2 + side {
            if gone || span[x] == nil { gone = true; span[x] = nil }
            x += dir
        }
    }
    var hole = Set<Int>()
    for (x, r) in span { for y in r.y0...r.y1 { hole.insert(idx(x, y)) } }
    for _ in 0..<2 { for i in Array(hole) { for j in [i - 1, i + 1, i - W, i + W] { hole.insert(j) } } }  // 안티앨리어싱 가장자리

    // 위 속눈썹 색·두께: 각 열 범위 맨 위의 어두운 구간
    var lashRuns: [Double] = [], lashColors: [RGB] = []
    for x in x0...x1 { if let r = span[x] {
        var y = r.y0, n = 0
        while y <= r.y1 && lum(rgb(idx(x, y))) < 90 { lashColors.append(rgb(idx(x, y))); n += 1; y += 1 }
        if n > 0 { lashRuns.append(Double(n)) }
    }}
    let lashThick = lashRuns.isEmpty ? 3 : lashRuns.sorted()[lashRuns.count / 2]
    let lashColor: RGB = lashColors.isEmpty ? (40, 30, 30)
        : (lashColors.map(\.r).reduce(0, +) / Double(lashColors.count), lashColors.map(\.g).reduce(0, +) / Double(lashColors.count),
           lashColors.map(\.b).reduce(0, +) / Double(lashColors.count))

    // 2) 둘레 피부에서 안쪽으로 번지게 채우기 (라플라스 보간)
    func usable(_ j: Int) -> Bool { !hole.contains(j) && isSkin(j) }
    var ring: [RGB] = []
    for i in hole { for j in [i - 1, i + 1, i - W, i + W] where usable(j) { ring.append(rgb(j)) } }
    let mean: RGB = (ring.map(\.r).reduce(0, +) / Double(ring.count), ring.map(\.g).reduce(0, +) / Double(ring.count), ring.map(\.b).reduce(0, +) / Double(ring.count))
    let holeList = Array(hole)
    for i in holeList { put(i, mean) }
    for _ in 0..<2000 {
        for i in holeList {
            var s: RGB = (0, 0, 0), n = 0.0
            for j in [i - 1, i + 1, i - W, i + W] where hole.contains(j) || usable(j) {
                let c = cur(j); s = (s.r + c.r, s.g + c.g, s.b + c.b); n += 1
            }
            if n > 0 { put(i, (s.r / n, s.g / n, s.b / n)) }
        }
    }

    // 지운 영역 바로 둘레에 남은 1~2px 속눈썹 점: 주변(2px 거리)보다 확 어두우면 주변 평균으로
    let bx0 = span.keys.min()! - 4, bx1 = span.keys.max()! + 4
    let by0 = span.values.map(\.y0).min()! - 4, by1 = span.values.map(\.y1).max()! + 6
    // 어두운 점은 눈 가운데 아래만 (위쪽은 눈썹·쌍꺼풀 선이 점선처럼 깨짐), 밝은 점(흰자 번짐)은 전체에서
    for _ in 0..<2 { for y in by0...by1 { for x in bx0...bx1 {
        let i = idx(x, y)
        guard !hole.contains(i) else { continue }
        let around = [(-2, 0), (2, 0), (0, -2), (0, 2), (-2, -2), (2, 2), (-2, 2), (2, -2)].map { cur(idx(x + $0.0, y + $0.1)) }
        let avg: RGB = (around.map(\.r).reduce(0, +) / 8, around.map(\.g).reduce(0, +) / 8, around.map(\.b).reduce(0, +) / 8)
        let c = cur(i)
        if y >= (y0 + y1) / 2 && lum(c) < lum(avg) - 35 && around.filter({ lum($0) < lum(c) + 20 }).count <= 2 { put(i, avg) }
        if lum(c) > lum(avg) + 25 && around.filter({ lum($0) > lum(c) - 15 }).count <= 2 { put(i, avg) }
    }}}

    // 3) 감은 선 ‿: 눈 범위의 drop 높이, 양 끝으로 갈수록 살짝 올라가고 가늘어진다
    let ex0 = span.keys.min()!, ex1 = span.keys.max()!
    let ew = Double(ex1 - ex0)
    let spanTop = Double(span.values.map(\.y0).min()!), spanBot = Double(span.values.map(\.y1).max()!)
    let base = spanTop + (spanBot - spanTop) * drop
    // 원래 눈의 기울기(왼쪽·오른쪽 끝 위치)를 따라간다
    func colMid(_ x: Int) -> Double { let r = span[x]!; return Double(r.y0 + r.y1) / 2 }
    _ = colMid
    let tilt = 0.5 * (Double(top[x1]! + bot[x1]!) / 2 - Double(top[x0]! + bot[x0]!) / 2) / max(1, w)
    let midX = Double(ex0 + ex1) / 2
    let sag = (spanBot - spanTop) * 0.18
    for x in (ex0 + 1)..<ex1 {
        let u = (Double(x) - Double(ex0)) / ew
        let cy = base + tilt * (Double(x) - midX) + sag * (sin(.pi * u) - 0.5)
        let half = lashThick * thin / 2 * (0.35 + 0.65 * pow(sin(.pi * u), 0.6))
        for y in Int(cy - half - 2)...Int(cy + half + 2) {
            let cov = min(1, max(0, half + 0.5 - abs(Double(y) + 0.5 - cy)))
            if cov > 0 { put(idx(x, y), mix(cur(idx(x, y)), lashColor, cov)) }
        }
    }
}

var out = img.map { UInt8(max(0, min(255, $0.rounded()))) }
let ctx = CGContext(data: &out, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent("closed.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
print("eyes", eyes.count)
