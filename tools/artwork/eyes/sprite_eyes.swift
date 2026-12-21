import AppKit
import ImageIO
import UniformTypeIdentifiers
// 3D 렌더처럼 눈동자에 음영·반사가 있는 그림의 눈을 앱이 굴릴 수 있게 만든다.
// 눈동자를 도형으로 다시 그리지 않고, 원래 눈동자를 잘라낸 이미지(pupil_N.png)를 그대로 움직인다.
// 사용법: swiftc -O sprite_eyes.swift -o sprite_eyes && ./sprite_eyes <캐릭터 폴더> <설정.json>
// 설정.json: {"eyes": [{"cx": 눈동자 중심 x, "cy": 중심 y, "r": 반지름, "seed": [흰자 안 아무 점 x, y]}, ...],
//             "rangeX": 좌우로 움직일 거리, "rangeY": 위아래로 움직일 거리, "shadow": 눈동자 아래 그림자도 메울지(기본 true)}
// 눈동자가 눈꺼풀 선에 바짝 붙어 있어도 선은 남긴다: 눈동자와 이어진 어두운 픽셀만 잘라내고 메운다.
// 입력: idle.png  출력: pupil_N.png, eyes_base.png(눈동자 자리를 둘레 흰자 음영으로 메움), eyes_mask.png(흰자+눈동자), eyes.json
// 감은 눈은 이후 anime_lids.swift로 만든다.

struct EyeSpec: Decodable { let cx: Double, cy: Double, r: Double; let seed: [Int] }
struct Spec: Decodable { let eyes: [EyeSpec]; let rangeX: Double; let rangeY: Double; let shadow: Bool? }

let a = CommandLine.arguments
let dir = URL(fileURLWithPath: a[1])
let spec = try! JSONDecoder().decode(Spec.self, from: Data(contentsOf: URL(fileURLWithPath: a[2])))
let src = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(dir.appendingPathComponent("idle.png") as CFURL, nil)!, 0, nil)!
let W = src.width, H = src.height
var px = [UInt8](repeating: 0, count: W * H * 4)
let c0 = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c0.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))

func idx(_ x: Int, _ y: Int) -> Int { y * W + x }
func chroma(_ i: Int) -> Int { max(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) - min(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) }
func lum(_ i: Int) -> Int { (Int(px[i*4]) + Int(px[i*4+1]) + Int(px[i*4+2])) / 3 }
// 흰자: 무채색이고 그늘진 곳까지 (어두운 눈동자는 제외)
func isSclera(_ i: Int) -> Bool { px[i*4+3] > 250 && chroma(i) < 28 && lum(i) > 120 }

func save(_ buf: [UInt8], _ w: Int, _ h: Int, _ name: String) {
    var b = buf
    let ctx = CGContext(data: &b, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let d = CGImageDestinationCreateWithURL(dir.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(d, ctx.makeImage()!, nil); CGImageDestinationFinalize(d)
}

var base = px.map { Double($0) }
var mask = [UInt8](repeating: 0, count: W * H * 4)
var entries: [String] = []

for (n, e) in spec.eyes.enumerated() {
    // 0) 눈동자 픽셀: 안쪽(반사광 포함) + 거기서 이어진 어두운 픽셀(r+1 이내). 눈꺼풀 선이 닿아 있어도 원 밖은 남는다.
    var pupilPx = Set<Int>(), pst: [Int] = []
    for y in Int(e.cy - e.r)...Int(e.cy + e.r) { for x in Int(e.cx - e.r)...Int(e.cx + e.r)
        where hypot(Double(x) + 0.5 - e.cx, Double(y) + 0.5 - e.cy) <= e.r - 3 { pst.append(idx(x, y)) } }
    while let i = pst.popLast() {
        guard !pupilPx.contains(i) else { continue }
        let d = hypot(Double(i % W) + 0.5 - e.cx, Double(i / W) + 0.5 - e.cy)
        guard d <= e.r - 3 || (d <= e.r + 1 && lum(i) < 120) else { continue }
        pupilPx.insert(i)
        pst += [i - 1, i + 1, i - W, i + W]
    }
    // 둘레 2px (흰자와 섞인 가장자리)까지
    var pupilNear = pupilPx
    for _ in 0..<2 { for i in pupilNear { for j in [i - 1, i + 1, i - W, i + W] where lum(j) >= 120 { pupilNear.insert(j) } } }
    // 1) 눈동자 잘라내기: 반지름 r 원, 가장자리 1.5px 부드럽게 (눈동자 픽셀 밖은 버린다)
    let size = Int((e.r * 2 + 4).rounded(.up))
    let ox = Int((e.cx - Double(size) / 2).rounded()), oy = Int((e.cy - Double(size) / 2).rounded())
    var pupil = [UInt8](repeating: 0, count: size * size * 4)
    for y in 0..<size { for x in 0..<size {
        let d = hypot(Double(ox + x) + 0.5 - e.cx, Double(oy + y) + 0.5 - e.cy)
        let al = min(1, max(0, (e.r - d) / 1.5 + 0.5))
        let i = idx(ox + x, oy + y), o = (y * size + x) * 4
        guard al > 0, pupilNear.contains(i) else { continue }
        for k in 0..<3 { pupil[o + k] = UInt8(Double(px[i*4+k]) * al) }  // premultiplied
        pupil[o + 3] = UInt8(al * 255)
    }}
    save(pupil, size, size, "pupil_\(n).png")

    // 2) 흰자 영역(시드에서 flood) + 눈동자 원
    var white = Set<Int>(), stack = [idx(e.seed[0], e.seed[1])]
    while let i = stack.popLast() {
        guard !white.contains(i), isSclera(i) else { continue }
        white.insert(i)
        stack += [i - 1, i + 1, i - W, i + W]
    }
    // 메울 자리: 눈동자 원(+4px 번짐) + 눈동자 아래 흰자에 드리운 그림자(무채색이면서 둘레 흰자보다 어두운 곳, r+16 이내)
    var hole = Set<Int>()
    let far = e.r + 16
    for y in Int(e.cy - far)...Int(e.cy + far) { for x in Int(e.cx - far)...Int(e.cx + far) {
        let i = idx(x, y), d = hypot(Double(x) + 0.5 - e.cx, Double(y) + 0.5 - e.cy)
        if (d <= e.r + 4 && (pupilNear.contains(i) || (lum(i) >= 120 && chroma(i) < 28))) || (spec.shadow != false && d <= far && px[i*4+3] > 250 && chroma(i) < 28 && lum(i) < 170 && lum(i) > 20 && white.contains(i) == false && y > Int(e.cy)) {
            hole.insert(i)
        }
    }}
    // 그림자 쪽 흰자 중 어두운 부분도 (흰자로 분류됐지만 그늘이 짙은 곳)
    for i in white where lum(i) < 175 && spec.shadow != false {
        let x = i % W, y = i / W
        if y > Int(e.cy) && hypot(Double(x) + 0.5 - e.cx, Double(y) + 0.5 - e.cy) <= far { hole.insert(i) }
    }
    white.subtract(hole)
    let eyeArea = white.union(hole)
    // 마스크: 흰자 + 눈동자 원 (눈꺼풀에 가려지지 않은 부분만이 의미 있으므로 원은 흰자와 겹치는 행 범위로 제한하지 않는다)
    for i in eyeArea where hole.contains(i) == false || px[i*4+3] > 0 { mask[i*4] = 255; mask[i*4+1] = 255; mask[i*4+2] = 255; mask[i*4+3] = 255 }

    // 3) 눈동자 자리 메우기: 둘레 흰자에서 번지게 (라플라스 보간). 흰자 밖(눈꺼풀)은 기준에서 제외.
    let fill = Array(hole)
    let ring = hole.flatMap { i in [i - 1, i + 1, i - W, i + W].filter { !hole.contains($0) && white.contains($0) } }
    var mean = (0.0, 0.0, 0.0)
    for j in ring { mean.0 += Double(px[j*4]); mean.1 += Double(px[j*4+1]); mean.2 += Double(px[j*4+2]) }
    mean = (mean.0 / Double(ring.count), mean.1 / Double(ring.count), mean.2 / Double(ring.count))
    for i in fill { base[i*4] = mean.0; base[i*4+1] = mean.1; base[i*4+2] = mean.2; base[i*4+3] = 255 }
    for _ in 0..<3000 {
        for i in fill {
            var s = (0.0, 0.0, 0.0), c = 0.0
            for j in [i - 1, i + 1, i - W, i + W] where hole.contains(j) || white.contains(j) {
                s.0 += base[j*4]; s.1 += base[j*4+1]; s.2 += base[j*4+2]; c += 1
            }
            if c > 0 { base[i*4] = s.0 / c; base[i*4+1] = s.1 / c; base[i*4+2] = s.2 / c }
        }
    }
    entries.append(String(format: #"    {"x": %.1f, "y": %.1f, "rangeX": %.1f, "rangeY": %.1f, "image": "pupil_%d.png"}"#,
                          e.cx, e.cy, spec.rangeX, spec.rangeY, n))
    print("eye", n, "white px", white.count)
}

save(base.map { UInt8(max(0, min(255, $0.rounded()))) }, W, H, "eyes_base.png")
save(mask, W, H, "eyes_mask.png")
let json = """
{
  "base": "eyes_base.png",
  "mask": "eyes_mask.png",
  "eyes": [
\(entries.joined(separator: ",\n"))
  ],
  "pupilRadius": \(String(format: "%.1f", spec.eyes[0].r)),
  "pupilColor": "#111111",
  "highlight": false
}
"""
try! json.write(to: dir.appendingPathComponent("eyes.json"), atomically: true, encoding: .utf8)
