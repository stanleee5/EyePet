import AppKit
import ImageIO
import UniformTypeIdentifiers
// 흰 눈 + 굵은 외곽선 만화 캐릭터(심슨 등)의 감은 눈/웃는 눈을 만든다.
// 눈 위쪽 선(눈꺼풀 선)을 지우고 그 선을 아래로 내려 그려서, "위 선은 그대로인데 선이 하나 더 생긴" 모양이 되지 않게 한다.
// 사용법: swiftc -O lid_eyes.swift -o lid_eyes && ./lid_eyes <캐릭터 폴더> <피부 x> <피부 y> [감은 눈 높이 0~1 = 0.7] [곡률 배율 = 1] [slide]
//   기본: 위 선을 지우고 단색 피부로 덮은 뒤 선을 새로 그린다 (눈 위가 단색 피부인 그림, 예: homer).
//   keep: 둥근 눈 외곽선은 그대로 두고 눈 안쪽만 피부로 덮은 뒤, 위 선 모양(∩)의 눈꺼풀 선을 내려 그린다 (예: homer).
//   slide: 눈꺼풀이 그려져 있고 음영이 있는 그림(예: homer-donut)은 눈꺼풀 피부를 늘리고 선을 그대로 옮겨서 음영을 살린다.
// 입력: idle.png, eyes_mask.png (흰자+눈동자 영역)  출력: closed.png(눈꺼풀이 내려온 눈), done.png(웃는 눈 ^)

let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let skinAt = (Int(a[2])!, Int(a[3])!)
let drop = a.count > 4 ? Double(a[4])! : 0.7
let flatten = a.count > 5 ? Double(a[5])! : 1
let slide = a.count > 6 && a[6] == "slide"
let keepOutline = a.count > 6 && a[6] == "keep"  // 눈알 둥근 외곽선은 남기고 안쪽만 덮는다 (눈이 큰 그림에서 눈이 사라져 보이지 않게)

func load(_ name: String) -> (px: [UInt8], w: Int, h: Int) {
    let img = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(dir.appendingPathComponent(name) as CFURL, nil)!, 0, nil)!
    var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
    let ctx = CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8, bytesPerRow: img.width * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
    return (px, img.width, img.height)
}
// keep 모드는 원래 눈동자 흔적이 지워진 eyes_base.png에서 시작한다
let (px, W, H) = load(keepOutline && FileManager.default.fileExists(atPath: dir.appendingPathComponent("eyes_base.png").path) ? "eyes_base.png" : "idle.png")
let maskPx = load("eyes_mask.png").px

typealias RGB = (r: Double, g: Double, b: Double)
func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
func rgb(_ i: Int) -> RGB { (Double(px[i*4]), Double(px[i*4+1]), Double(px[i*4+2])) }
func dist(_ p: RGB, _ q: RGB) -> Double { abs(p.r - q.r) + abs(p.g - q.g) + abs(p.b - q.b) }
func isInk(_ i: Int) -> Bool { px[i*4+3] > 128 && max(rgb(i).r, rgb(i).g, rgb(i).b) < 110 }
func mix(_ p: RGB, _ q: RGB, _ t: Double) -> RGB { (p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t) }
func put(_ buf: inout [UInt8], _ i: Int, _ c: RGB) {
    buf[i*4] = UInt8(c.r.rounded()); buf[i*4+1] = UInt8(c.g.rounded()); buf[i*4+2] = UInt8(c.b.rounded()); buf[i*4+3] = 255
}
func average(_ cs: [RGB]) -> RGB {
    let n = Double(cs.count)
    return (cs.map(\.r).reduce(0, +) / n, cs.map(\.g).reduce(0, +) / n, cs.map(\.b).reduce(0, +) / n)
}
let skin = average((0..<25).map { k in rgb(idx(skinAt.0 + k % 5 - 2, skinAt.1 + k / 5 - 2)) })

// 눈마다 마스크 연결 영역
var inMask = Set<Int>()
for i in 0..<(W * H) where maskPx[i*4+3] > 128 { inMask.insert(i) }
var eyes: [Set<Int>] = [], seen = Set<Int>()
for s in inMask where !seen.contains(s) {
    var comp = Set<Int>(), stack = [s]
    while let i = stack.popLast() {
        guard inMask.contains(i), !comp.contains(i) else { continue }
        comp.insert(i)
        stack += [i - 1, i + 1, i - W, i + W]
    }
    seen.formUnion(comp)
    if comp.count > 30 { eyes.append(comp) }
}
eyes.sort { ($0.first! % W) < ($1.first! % W) }

/// 눈 위쪽 선: 열마다 흰자 맨 위 바로 위의 잉크 구간 (중심 y, 두께)
func topLine(_ eye: Set<Int>) -> (center: [Int: Double], run: [Int: Double], thick: Double, ink: RGB) {
    var top: [Int: Int] = [:]
    for i in eye { let x = i % W, y = i / W; top[x] = min(top[x] ?? y, y) }
    var center: [Int: Double] = [:], run: [Int: Double] = [:], inks: [RGB] = []
    for (x, yTop) in top {
        var y = yTop - 1, y1 = -1, y0 = -1
        while y > 0 && yTop - y < 20 {
            let i = idx(x, y)
            if isInk(i) { if y1 < 0 { y1 = y }; y0 = y; inks.append(rgb(i)) } else if y1 >= 0 { break }
            y -= 1
        }
        if y1 >= 0 { center[x] = Double(y0 + y1 + 1) / 2; run[x] = Double(y1 - y0 + 1) }
    }
    let thick = run.values.sorted()[run.count / 2]
    return (center, run, thick, average(inks))
}

func bounds(_ eye: Set<Int>) -> (x0: Int, x1: Int, y0: Int, y1: Int) {
    let xs = eye.map { $0 % W }, ys = eye.map { $0 / W }
    return (xs.min()!, xs.max()!, ys.min()!, ys.max()!)
}

/// 원래 위 선을 매끈한 곡선으로: 선 두께만큼만 잉크가 있는 열(진짜 선)은 그대로 쓰고,
/// 옆 외곽선과 섞이는 양 끝은 2차 곡선(기울기 포함, 최소제곱)으로 이은 뒤 5열 평균으로 다듬는다.
func smoothTop(_ eye: Set<Int>, _ line: (center: [Int: Double], run: [Int: Double]), _ thick: Double) -> [Int: Double] {
    let b = bounds(eye), mid = Double(b.x0 + b.x1) / 2
    let good = line.center.filter { line.run[$0.key]! <= thick * 1.6 }
    // y = c0 + c1·d + c2·d²  정규방정식 (3x3)
    var m = [[Double]](repeating: [0, 0, 0, 0], count: 3)
    for (x, y) in good {
        let d = Double(x) - mid, v = [1, d, d * d]
        for r in 0..<3 { for c in 0..<3 { m[r][c] += v[r] * v[c] }; m[r][3] += v[r] * y }
    }
    for p in 0..<3 { for r in 0..<3 where r != p {
        let f = m[r][p] / m[p][p]
        for c in 0..<4 { m[r][c] -= f * m[p][c] }
    }}
    let coef = (0..<3).map { m[$0][3] / m[$0][$0] }
    var raw: [Int: Double] = [:]
    for x in (b.x0 - 2)...(b.x1 + 2) {
        let d = Double(x) - mid
        raw[x] = good[x] ?? (coef[0] + coef[1] * d + coef[2] * d * d)
    }
    var out: [Int: Double] = [:]
    for x in b.x0...b.x1 { out[x] = (-2...2).map { raw[x + $0]! }.reduce(0, +) / 5 }
    return out
}

func eyeRegion(_ eye: Set<Int>, _ reach: Int) -> Set<Int> {
    var region = eye
    for i in eye { for dy in -reach...reach { for dx in -reach...reach where dx * dx + dy * dy <= reach * reach { region.insert(i + dx + dy * W) } } }
    return region
}

/// 눈마다 old(원래 위 선) → new(새 선)로 눈꺼풀을 내린다. new는 눈 안쪽에 걸치는 열만 그린다.
func render(_ newCurve: (Set<Int>, [Int: Double]) -> [Int: Double]) -> [UInt8] {
    var img = px
    for eye in eyes {
        let (center, run, thick, ink) = topLine(eye)
        let old = smoothTop(eye, (center, run), thick)
        let new = newCurve(eye, old)
        let half = thick / 2
        let region = eyeRegion(eye, Int(thick.rounded(.up)) + 2)
        let b = bounds(eye)
        // 선을 그릴 열: 새 선이 눈 안쪽을 지나는 곳
        let drawn = Set((b.x0...b.x1).filter { x in eye.contains(idx(x, Int(new[x]!.rounded()))) })
        let xa = drawn.min()!, xb = drawn.max()!
        func newY(_ x: Int) -> Double { new[min(max(x, xa), xb)]! }

        if slide {
            // 열마다: 눈꺼풀 피부(원래 선 위 band)를 새 선까지 늘리고, 원래 선을 새 위치로 옮기고, 그 아래 눈은 피부로
            func sample(_ x: Int, _ y: Double) -> RGB {
                let y0 = Int(y.rounded(.down)), t = y - Double(y0)
                return mix(rgb(idx(x, y0)), rgb(idx(x, y0 + 1)), t)
            }
            // 열마다 눈 아래 끝: 새 선이 그보다 내려가면 아래 외곽선을 따라가게
            var bottom: [Int: Int] = [:]
            for i in eye { bottom[i % W] = max(bottom[i % W] ?? 0, i / W) }
            let inkLum = (ink.r + ink.g + ink.b) / 3
            // 선 아래를 덮을 피부: 원래 선 바로 위는 그늘이 져서 줄무늬가 생기므로, 조금 더 위 피부색의 눈 전체 평균 한 가지로
            let w = b.x1 - b.x0
            let skinBelow = average(((b.x0 + w / 5)...(b.x1 - w / 5)).map { sample($0, old[$0]! - half - 10) })
            for x in b.x0...b.x1 {
                let o = old[x]!, n = max(o, min(new[x]!, Double(bottom[x]!) - half * 0.3)), shift = n - o
                let oTop = o - half - 1.5, nTop = n - half - 1.5
                // band: 원래 선 위로 잉크·배경을 만나기 전까지의 피부 (최대 내려가는 거리만큼)
                var bandTop = Int(oTop.rounded(.down))
                while Double(bandTop) > oTop - shift && !isInk(idx(x, bandTop - 1)) && px[idx(x, bandTop - 1)*4+3] > 250 { bandTop -= 1 }
                let lineEnd = Int((n + half + 1.5).rounded(.up))
                for y in bandTop...lineEnd {
                    let fy = Double(y), j = idx(x, y)
                    if fy <= nTop {
                        put(&img, j, sample(x, Double(bandTop) + (fy - Double(bandTop)) * (oTop - Double(bandTop)) / max(1, nTop - Double(bandTop))))
                    } else if fy - shift < o {
                        put(&img, j, sample(x, fy - shift))  // 선 윗부분은 그대로
                    } else if eye.contains(j) || fy - shift < o + half + 1.5 {
                        // 선 아랫부분: 원래는 흰자와 섞였으니 피부와 섞이도록 다시 계산
                        let c = sample(x, fy - shift), lum = (c.r + c.g + c.b) / 3
                        put(&img, j, mix(skinBelow, ink, min(1, max(0, (255 - lum) / (255 - inkLum)))))
                    }
                }
                for y in (lineEnd + 1)...(b.y1 + 1) where eye.contains(idx(x, y)) { put(&img, idx(x, y), skinBelow) }
            }
        } else {
            for j in region {
                let x = j % W, y = j / W
                if eye.contains(j) { put(&img, j, skin); continue }
                if keepOutline {
                    // 흰자 마스크 밖에 남은 흰 픽셀(눈동자를 지운 자리 등)도 피부로
                    let c = rgb(j)
                    if px[j*4+3] > 250 && min(c.r, c.g, c.b) > 170 { put(&img, j, skin) }
                    continue
                }
                // 둘레: 새 선보다 위쪽이고, 피부색이 아니고, 배경(투명) 가장자리가 아닌 픽셀만 피부로
                guard Double(y) < newY(x) - half, px[j*4+3] > 250, dist(rgb(j), skin) > 25 else { continue }
                let nearBg = [j - 2, j + 2, j - 2 * W, j + 2 * W, j - 1, j + 1, j - W, j + W].contains { px[$0*4+3] < 128 }
                if !nearBg { put(&img, j, skin) }
            }
            for x in drawn {
                let cy = new[x]!
                for y in Int(cy - half - 2)...Int(cy + half + 2) {
                    let j = idx(x, y)
                    guard region.contains(j) else { continue }
                    let coverage = min(1, max(0, half + 0.5 - abs(Double(y) + 0.5 - cy)))
                    if coverage > 0 { put(&img, j, mix(skin, ink, coverage)) }
                }
            }
        }
    }
    return img
}

// 감은 눈: 원래 위 선을 같은 모양으로 아래로 내린다 (곡률 배율로 평평하게 할 수 있음)
let closed = render { eye, old in
    let b = bounds(eye), mid = (b.x0 + b.x1) / 2
    let target = Double(b.y0) + Double(b.y1 - b.y0) * drop
    return old.mapValues { target + ($0 - old[mid]!) * flatten }
}
// 웃는 눈: 위로 볼록한 ^ 곡선
let done = render { eye, old in
    let b = bounds(eye)
    let h = Double(b.y1 - b.y0), w = Double(b.x1 - b.x0)
    var curve: [Int: Double] = [:]
    for x in b.x0...b.x1 {
        let u = (Double(x) - Double(b.x0)) / w
        curve[x] = max(old[x]!, Double(b.y0) + h * 0.75 - h * 0.35 * sin(.pi * u))
    }
    return curve
}

func save(_ buf: [UInt8], _ name: String) {
    var b = buf
    let ctx = CGContext(data: &b, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
}
save(closed, "closed.png")
save(done, "done.png")
print("eyes", eyes.count, "skin", skin)
