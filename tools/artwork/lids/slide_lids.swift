import AppKit
import ImageIO
import UniformTypeIdentifiers
// 3D 렌더처럼 눈꺼풀이 입체로 그려진 그림의 감은 눈: 흰자 바로 위의 눈꺼풀 띠를 아래로 늘려서 흰자를 덮는다.
// 눈꺼풀 아래 가장자리(그늘)가 흰자 아래 끝까지 내려와서, 위아래 눈꺼풀이 맞닿은 모습이 된다.
// 사용법: swiftc -O slide_lids.swift -o slide_lids && ./slide_lids <캐릭터 폴더> [눈꺼풀 띠 두께 = 눈 높이의 0.3] [fill]
//   fill: 늘리지 않고, 눈 영역을 둘레 피부에서 번지듯 채운 뒤(라플라스 보간) 눈꺼풀이 맞닿는 부드러운 주름 선을 그린다.
//         눈꺼풀에 주름·하이라이트가 많아 늘리면 줄무늬가 생기는 그림(예: pepe)에 쓴다.
// 입력: idle.png, eyes_mask.png(흰자+눈동자)  출력: closed.png

let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let bandRatio = a.count > 2 ? Double(a[2])! : 0.3
let fillMode = a.count > 3 && a[3] == "fill"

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
func idx(_ x: Int, _ y: Int) -> Int { y * W + x }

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

var out = px
func sample(_ x: Int, _ y: Double) -> [Double] {
    let y0 = Int(y.rounded(.down)), t = y - Double(y0)
    return (0..<4).map { k in Double(px[idx(x, y0)*4+k]) * (1 - t) + Double(px[idx(x, y0 + 1)*4+k]) * t }
}
func chroma(_ i: Int) -> Int { max(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) - min(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) }
for maskEye in eyes {
    // 마스크 밖으로 이어진 그늘진 흰자(무채색)까지 포함 (눈꼬리 쪽 회색 흰자가 남지 않게)
    let mxs = maskEye.map { $0 % W }, mys = maskEye.map { $0 / W }
    let bx0 = mxs.min()! - 20, bx1 = mxs.max()! + 20, by0 = mys.min()! - 6, by1 = mys.max()! + 6
    var eye = Set<Int>(), stack = Array(maskEye)
    while let i = stack.popLast() {
        let x = i % W, y = i / W
        guard !eye.contains(i), x >= bx0, x <= bx1, y >= by0, y <= by1 else { continue }
        guard maskEye.contains(i) || (px[i*4+3] > 250 && chroma(i) < 45) else { continue }
        eye.insert(i)
        stack += [i - 1, i + 1, i - W, i + W]
    }
    var rawTop: [Int: Int] = [:], rawBot: [Int: Int] = [:]
    for i in eye { let x = i % W, y = i / W; rawTop[x] = min(rawTop[x] ?? y, y); rawBot[x] = max(rawBot[x] ?? y, y) }
    // 경계가 들쭉날쭉하면 늘린 눈꺼풀 가장자리도 들쭉날쭉하므로, 위는 7열 중 가장 높은 곳·아래는 가장 낮은 곳을 써서 매끈하게
    var minTop: [Int: Double] = [:], maxBot: [Int: Double] = [:]
    for x in rawTop.keys {
        minTop[x] = Double((-3...3).compactMap { rawTop[x + $0] }.min()!)
        maxBot[x] = Double((-3...3).compactMap { rawBot[x + $0] }.max()!)
    }
    // 그다음 15열 평균으로 곡선처럼
    var top: [Int: Double] = [:], bot: [Int: Double] = [:]
    for x in rawTop.keys {
        let t = (-7...7).compactMap { minTop[x + $0] }, b = (-7...7).compactMap { maxBot[x + $0] }
        top[x] = t.reduce(0, +) / Double(t.count) - 1; bot[x] = b.reduce(0, +) / Double(b.count)
    }
    let h = bot.values.max()! - top.values.min()!
    if fillMode {
        // 눈 영역(+3px) 을 라플라스 보간으로 채운다
        var hole = [Bool](repeating: false, count: W * H)
        var list: [Int] = []
        for (x, t) in top { for y in Int(t) - 2...Int(bot[x]!) + 3 { let i = idx(x, y); if !hole[i] { hole[i] = true; list.append(i) } } }
        for i in eye { for dy in -3...3 { for dx in -3...3 { let j = i + dx + dy * W; if !hole[j] { hole[j] = true; list.append(j) } } } }
        var v = (0..<(W * H * 3)).map { Double(px[($0 / 3) * 4 + $0 % 3]) }
        let ring: [Int] = list.flatMap { i -> [Int] in [i - 1, i + 1, i - W, i + W].filter { !hole[$0] && px[$0*4+3] > 250 } }
        for k in 0..<3 {
            var sum = 0.0
            for j in ring { sum += v[j * 3 + k] }
            let m = sum / Double(ring.count)
            for i in list { v[i * 3 + k] = m }
        }
        for _ in 0..<4000 {
            for i in list {
                var s0 = 0.0, s1 = 0.0, s2 = 0.0, n = 0.0
                for j in [i - 1, i + 1, i - W, i + W] where hole[j] || px[j*4+3] > 250 {
                    s0 += v[j*3]; s1 += v[j*3+1]; s2 += v[j*3+2]; n += 1
                }
                if n > 0 { v[i*3] = s0 / n; v[i*3+1] = s1 / n; v[i*3+2] = s2 / n }
            }
        }
        for i in list { for k in 0..<3 { out[i*4+k] = UInt8(max(0, min(255, v[i*3+k].rounded()))) }; out[i*4+3] = 255 }
        // 주름: 위·아래 눈꺼풀이 맞닿는 곳(눈 높이 62%)에 부드럽게 어두운 선, 양 끝으로 갈수록 옅고 가늘게
        let xs = top.keys.sorted(), x0 = Double(xs.first!), x1 = Double(xs.last!)
        for x in xs {
            let u = (Double(x) - x0) / (x1 - x0)
            let fade = pow(sin(.pi * u), 0.7)
            let cy = top[x]! + (bot[x]! - top[x]!) * 0.62
            let width = h * 0.035 * (0.5 + 0.5 * fade)
            for y in Int(cy - width * 3)...Int(cy + width * 3) {
                let d = (Double(y) + 0.5 - cy) / width
                // 선 위는 그늘(어둡게), 아래는 살짝 하이라이트
                let dark = 0.45 * fade * exp(-d * d / 2)
                let light = 0.12 * fade * exp(-pow(d - 2.2, 2) / 2)
                let i = idx(x, y)
                for k in 0..<3 {
                    let c = Double(out[i*4+k])
                    out[i*4+k] = UInt8(max(0, min(255, c * (1 - dark) + (255 - c) * light)))
                }
            }
        }
        continue
    }
    let band = max(6, h * bandRatio)
    // 눈꺼풀 아래 가장자리 바로 아래 흰자와 섞인 1~2px, 흰자 아래 끝 번짐 2px도 덮는다
    let over = 3
    for (x, t) in top {
        let b = bot[x]!
        let srcTop = t - band, srcBot = t - 2                // 눈꺼풀 띠 (흰자와 섞인 줄은 빼고)
        let dstTop = srcTop, dstBot = b + Double(over)       // 흰자 아래 끝까지 늘린다
        for y in Int(dstTop)...Int(dstBot) {
            let u = (Double(y) - dstTop) / (dstBot - dstTop)
            let c = sample(x, srcTop + u * (srcBot - srcTop))
            for k in 0..<4 { out[idx(x, y)*4+k] = UInt8(max(0, min(255, c[k].rounded()))) }
        }
    }
}
var buf = out
let ctx = CGContext(data: &buf, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent("closed.png") as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
print("eyes", eyes.count)
