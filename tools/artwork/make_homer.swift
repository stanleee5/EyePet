import AppKit
import ImageIO
import UniformTypeIdentifiers

// 사용법: swiftc -O make_homer.swift -o make_homer && ./make_homer <입력.jpg> <출력폴더>
// closed.png/done.png는 이후 lid_eyes.swift로 다시 만든다 (./lid_eyes <출력폴더> 160 60 0.45)
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let outDir = URL(fileURLWithPath: CommandLine.arguments[2])
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let src = CGImageSourceCreateWithURL(input as CFURL, nil)!
let cg = CGImageSourceCreateImageAtIndex(src, 0, nil)!
let W = cg.width, H = cg.height

struct Px { var r, g, b, a: UInt8 }
var base = [Px](repeating: Px(r: 0, g: 0, b: 0, a: 0), count: W * H)
base.withUnsafeMutableBytes { buf in
    let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
}
func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
func bright(_ p: Px) -> Int { min(Int(p.r), Int(p.g), Int(p.b)) }

/// 4방향 flood fill. 조건을 만족하는 연결 영역을 반환.
func flood(_ seeds: [(Int, Int)], _ ok: (Int, Int) -> Bool) -> Set<Int> {
    var seen = Set<Int>()
    var stack = seeds.filter { ok($0.0, $0.1) }
    while let (x, y) = stack.popLast() {
        let i = idx(x, y)
        if seen.contains(i) { continue }
        seen.insert(i)
        for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let nx = x + dx, ny = y + dy
            if nx >= 0, ny >= 0, nx < W, ny < H, !seen.contains(idx(nx, ny)), ok(nx, ny) { stack.append((nx, ny)) }
        }
    }
    return seen
}

// 1) 테두리에서 이어진 흰 배경 제거
var borderSeeds: [(Int, Int)] = []
for x in 0..<W { borderSeeds += [(x, 0), (x, H - 1)] }
for y in 0..<H { borderSeeds += [(0, y), (W - 1, y)] }
let bg = flood(borderSeeds) { bright(base[idx($0, $1)]) > 225 }
for i in bg { base[i] = Px(r: 0, g: 0, b: 0, a: 0) }
// 1-2) 배경과 이어지지 않은 흰 영역(머리카락 사이 등) 목록
var labeled = Set<Int>()
var whiteComponents: [Set<Int>] = []
for y in 0..<H { for x in 0..<W {
    let i = idx(x, y)
    guard !labeled.contains(i), base[i].a > 0, bright(base[i]) > 225 else { continue }
    let comp = flood([(x, y)]) { base[idx($0, $1)].a > 0 && bright(base[idx($0, $1)]) > 225 }
    labeled.formUnion(comp)
    whiteComponents.append(comp)
}}
// 머리카락 가닥 사이에 갇힌 흰 영역(이미지 맨 위쪽)은 배경이다.
var transparent = bg
for c in whiteComponents where c.map({ $0 / W }).max()! < 30 {
    for i in c { base[i] = Px(r: 0, g: 0, b: 0, a: 0) }
    transparent.formUnion(c)
}

// 1-3) 외곽선 바깥쪽 번짐(JPEG 노이즈, 흰 테두리) 정리:
// 투명 영역에서 어두운 선을 넘지 않고 2px 안에 닿는 회색 픽셀을 "검은 선 + 흰 배경"의 혼합으로 보고 반투명 검정으로 바꾼다.
do {
    var depth = [Int: Int]()
    var queue: [Int] = []
    for i in transparent { depth[i] = 0; queue.append(i) }
    var head = 0
    while head < queue.count {
        let i = queue[head]; head += 1
        let d = depth[i]!
        guard d < 2 else { continue }
        let x = i % W, y = i / W
        for dy in -1...1 { for dx in -1...1 where dx != 0 || dy != 0 {
            let nx = x + dx, ny = y + dy
            guard nx >= 0, ny >= 0, nx < W, ny < H else { continue }
            let j = idx(nx, ny)
            guard depth[j] == nil, base[j].a > 0 else { continue }
            depth[j] = d + 1
            let p = base[j]
            let mx = max(p.r, p.g, p.b), mn = min(p.r, p.g, p.b)
            guard Int(mx) - Int(mn) < 60 else { continue }  // 노란 피부 등 색 있는 픽셀은 건드리지 않음
            let lum = (Double(p.r) + Double(p.g) + Double(p.b)) / 3
            let alpha = min(1, max(0, (255 - lum) / (255 - 30)))
            let v = UInt8(30 * alpha)
            base[j] = Px(r: v, g: v, b: v, a: UInt8(alpha * 255))
            if lum > 60 { queue.append(j) }  // 진한 선 안쪽으로는 더 들어가지 않는다
        }}
    }
}

if CommandLine.arguments.count > 3 {
    for c in whiteComponents where c.count > 3 {
        let xs = c.map { $0 % W }, ys = c.map { $0 / W }
        print("white comp n=\(c.count) x=\(xs.min()!)...\(xs.max()!) y=\(ys.min()!)...\(ys.max()!)")
    }
    exit(0)
}

// 2) 눈 찾기: 추정 위치 근처의 흰 픽셀에서 시작
func nearestWhite(_ gx: Int, _ gy: Int) -> (Int, Int) {
    for r in 0..<25 { for dy in -r...r { for dx in -r...r {
        let x = gx + dx, y = gy + dy
        if base[idx(x, y)].a > 0, bright(base[idx(x, y)]) > 220 { return (x, y) }
    }}}
    fatalError("eye not found near \(gx),\(gy)")
}

struct Eye {
    var interior: Set<Int>  // 흰자 + 눈동자
    var cx: Double, cy: Double, rx: Double, ry: Double
    var pupilR: Double
    var pupilCenter: (Double, Double)
}

/// guess: 흰자 안쪽 아무 점, pupilGuess: 원본 눈동자 대략 위치
func findEye(_ guess: (Int, Int), pupilGuess: (Double, Double)) -> Eye {
    let seed = nearestWhite(guess.0, guess.1)
    let white = flood([seed]) { base[idx($0, $1)].a > 0 && bright(base[idx($0, $1)]) > 150 }
    let xs = white.map { $0 % W }, ys = white.map { $0 / W }
    let x0 = xs.min()!, x1 = xs.max()!, y0 = ys.min()!, y1 = ys.max()!
    let ecx = Double(x0 + x1 + 1) / 2, ecy = Double(y0 + y1 + 1) / 2
    let erx = Double(x1 - x0 + 1) / 2, ery = Double(y1 - y0 + 1) / 2
    // 다시 그릴 영역 = 눈 타원 안에서 흰자 + 원래 눈동자. 코처럼 눈을 가리는 부분과 테두리는 건드리지 않는다.
    var interior = Set<Int>()
    for y in (y0 - 2)...(y1 + 2) { for x in (x0 - 2)...(x1 + 2) {
        let i = idx(x, y)
        let fx = Double(x) + 0.5, fy = Double(y) + 0.5
        let u = (fx - ecx) / erx, v = (fy - ecy) / ery
        if white.contains(i) { interior.insert(i); continue }
        guard u * u + v * v <= 1 else { continue }
        let p = base[i]
        let nearPupil = hypot(fx - pupilGuess.0, fy - pupilGuess.1) <= 6
        if (nearPupil && bright(p) < 140 && u * u + v * v <= 0.8) { interior.insert(i) }
    }}
    print("eye bbox", x0, y0, x1, y1, "interior", interior.count)
    return Eye(interior: interior, cx: ecx, cy: ecy, rx: erx, ry: ery, pupilR: 4.5, pupilCenter: pupilGuess)
}

let eyes = [findEye((200, 100), pupilGuess: (224, 108)), findEye((243, 100), pupilGuess: (265, 108))]
let skin = base[idx(200, 40)]
print("skin", skin)
let ink = Px(r: 25, g: 25, b: 25, a: 255)
let white = Px(r: 255, g: 255, b: 255, a: 255)

/// 원래 눈동자가 테두리에 붙어 있던 자리는 지워도 테두리가 두껍게 혹처럼 남는다.
/// 그 근처만 눈 타원 기준으로 다시 그린다: 안쪽은 흰색, 테두리 두께(약 3px)만 검정.
func cleanPupilRemnants(_ img: inout [Px], fill: Px) {
    for e in eyes {
        let (px0, py0) = e.pupilCenter
        for y in Int(py0) - 8...Int(py0) + 8 { for x in Int(px0) - 8...Int(px0) + 8 {
            let fx = Double(x) + 0.5, fy = Double(y) + 0.5
            guard hypot(fx - px0, fy - py0) <= 7 else { continue }
            let r = hypot((fx - e.cx) / e.rx, (fy - e.cy) / e.ry)
            let i = idx(x, y)
            if r < 1.0 { img[i] = fill }
            else if r < 1.0 + 3.0 / e.rx { img[i] = ink }
        }}
    }
}

/// 눈동자를 (dx, dy)만큼 (눈 반경 비율) 옮겨 그린 이미지
func withPupils(_ dx: Double, _ dy: Double) -> [Px] {
    var img = base
    for e in eyes {
        let maxX = max(0, e.rx - e.pupilR - 4), maxY = max(0, e.ry - e.pupilR - 4)
        let pcx = e.cx + dx * maxX, pcy = e.cy + dy * maxY
        for i in e.interior {
            let x = Double(i % W) + 0.5, y = Double(i / W) + 0.5
            let d = hypot(x - pcx, y - pcy)
            img[i] = d <= e.pupilR ? ink : white
        }
    }
    return img
}

/// 눈을 피부색으로 덮고 곡선(감은 눈 / 웃는 눈)을 그린 이미지
func withLids(happy: Bool) -> [Px] {
    var img = base
    cleanPupilRemnants(&img, fill: skin)
    for e in eyes {
        for i in e.interior { img[i] = skin }
        for i in e.interior {
            let x = Double(i % W) + 0.5, y = Double(i / W) + 0.5
            let u = (x - e.cx) / e.rx  // -1...1
            guard abs(u) < 0.85 else { continue }
            // 감은 눈: 아래로 볼록(‿), 웃는 눈: 위로 볼록(^)
            let curve = happy ? e.cy + e.ry * 0.25 - e.ry * 0.45 * (1 - u * u)
                              : e.cy - e.ry * 0.05 + e.ry * 0.3 * (1 - u * u)
            // 원본 외곽선과 비슷한 두께(약 2px)로, 가장자리는 부드럽게 섞는다
            let coverage = min(1, max(0, (1.25 - abs(y - curve)) / 0.6))
            guard coverage > 0 else { continue }
            func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(Double(a) * (1 - coverage) + Double(b) * coverage) }
            img[i] = Px(r: mix(skin.r, ink.r), g: mix(skin.g, ink.g), b: mix(skin.b, ink.b), a: 255)
        }
    }
    return img
}

// 내용 영역으로 자르기
var cx0 = W, cy0 = H, cx1 = 0, cy1 = 0
for y in 0..<H { for x in 0..<W where base[idx(x, y)].a > 0 {
    cx0 = min(cx0, x); cx1 = max(cx1, x); cy0 = min(cy0, y); cy1 = max(cy1, y)
}}
let crop = CGRect(x: cx0, y: cy0, width: cx1 - cx0 + 1, height: cy1 - cy0 + 1)

func makeImage(_ px: [Px]) -> CGImage {
    var copy = px
    let full = copy.withUnsafeMutableBytes { buf -> CGImage in
        let ctx = CGContext(data: buf.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
    return full.cropping(to: crop)!
}

func write(_ name: String, _ frames: [[Px]], delay: Double = 0) {
    let type = frames.count > 1 ? UTType.gif : UTType.png
    let d = CGImageDestinationCreateWithURL(outDir.appendingPathComponent(name) as CFURL, type.identifier as CFString, frames.count, nil)!
    if frames.count > 1 {
        CGImageDestinationSetProperties(d, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
    }
    for f in frames {
        let props = frames.count > 1 ? [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: delay]] as CFDictionary : nil
        CGImageDestinationAddImage(d, makeImage(f), props)
    }
    CGImageDestinationFinalize(d)
}

write("idle.png", [base])
write("alert.png", [withPupils(0, -1)])
let n = 24
write("exercise.gif", (0..<n).map { k in
    let a = Double(k) / Double(n) * 2 * .pi
    return withPupils(cos(a), sin(a))
}, delay: 0.11)
write("closed.png", [withLids(happy: false)])
write("done.png", [withLids(happy: true)])
// 앱이 눈동자를 직접 그리는 데 쓰는 파일들 (eyes.json 형식은 LiveEyes.swift의 Config 참고)
var blank = base
cleanPupilRemnants(&blank, fill: white)
var mask = [Px](repeating: Px(r: 0, g: 0, b: 0, a: 0), count: W * H)
for e in eyes { for i in e.interior { blank[i] = white; mask[i] = white } }
write("eyes_base.png", [blank])
write("eyes_mask.png", [mask])
let eyeEntries = eyes.map { e -> String in
    let rangeX = max(0, e.rx - e.pupilR - 4), rangeY = max(0, e.ry - e.pupilR - 4)
    return String(format: #"    {"x": %.1f, "y": %.1f, "rangeX": %.1f, "rangeY": %.1f}"#,
                  e.cx - crop.minX, e.cy - crop.minY, rangeX, rangeY)
}
let json = """
{
  "base": "eyes_base.png",
  "mask": "eyes_mask.png",
  "eyes": [
\(eyeEntries.joined(separator: ",\n"))
  ],
  "pupilRadius": \(eyes[0].pupilR),
  "pupilColor": "#191919",
  "highlight": true
}
"""
try! json.write(to: outDir.appendingPathComponent("eyes.json"), atomically: true, encoding: .utf8)
print("crop", crop)
