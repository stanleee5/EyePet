import AppKit
import ImageIO
import UniformTypeIdentifiers
// 투명 배경을 흉내 낸 회색 체크무늬가 그대로 그려진 이미지(AI 생성 이미지에 흔함)에서 배경을 지운다.
// 사용법: swiftc -O checker_bg_cutout.swift -o checker_bg_cutout && ./checker_bg_cutout <입력> <출력.png> [출력 최대 폭 = 1000] [light]
//   light: 흰색/연회색 체크무늬. 인물이 검은 외곽선으로 둘러싸여 있어야 한다 (안쪽 흰 부분까지 번지지 않게).
// 가장자리에서 이어진 무채색(체크무늬 두 회색) 영역을 배경으로 보고 투명하게 만든 뒤, 인물 둘레만 남기고 잘라낸다.
// 경계의 섞인 픽셀은 채도로 불투명도를 정하고 배경 회색을 빼서 회색 테두리가 남지 않게 한다. 인물이 무채색이면 쓸 수 없다.
let a = CommandLine.arguments
let src = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: a[1]) as CFURL, nil)!, 0, nil)!
let maxW = a.count > 3 ? Int(a[3])! : 1000
let light = a.count > 4 && a[4] == "light"
let W = src.width, H = src.height
var px = [UInt8](repeating: 0, count: W * H * 4)
let c0 = CGContext(data: &px, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
c0.draw(src, in: CGRect(x: 0, y: 0, width: W, height: H))

func chroma(_ i: Int) -> Int { max(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) - min(Int(px[i*4]), Int(px[i*4+1]), Int(px[i*4+2])) }
func lum(_ i: Int) -> Int { (Int(px[i*4]) + Int(px[i*4+1]) + Int(px[i*4+2])) / 3 }
// 체크무늬 회색 (어두운 칸/밝은 칸 + 그 사이 번짐)
func isChecker(_ i: Int) -> Bool { chroma(i) <= 10 && (light ? lum(i) >= 185 : lum(i) >= 35 && lum(i) <= 125) }

// 1) 가장자리에서 flood fill
var bg = [Bool](repeating: false, count: W * H)
var stack: [Int] = []
for x in 0..<W { stack.append(x); stack.append((H - 1) * W + x) }
for y in 0..<H { stack.append(y * W); stack.append(y * W + W - 1) }
while let i = stack.popLast() {
    guard !bg[i], isChecker(i) else { continue }
    bg[i] = true
    let x = i % W, y = i / W
    if x > 0 { stack.append(i - 1) }; if x < W - 1 { stack.append(i + 1) }
    if y > 0 { stack.append(i - W) }; if y < H - 1 { stack.append(i + W) }
}

// 2) 배경 옆 경계 픽셀(3px 이내): 채도가 낮을수록 투명하게, 바로 옆 배경 회색을 빼서 색을 되살린다
var out = px
var dist = [Int](repeating: Int.max, count: W * H)
var frontier: [Int] = []
for i in 0..<(W * H) where bg[i] { dist[i] = 0; frontier.append(i) }
for d in 1...3 {
    var next: [Int] = []
    for i in frontier { for j in [i - 1, i + 1, i - W, i + W] where j >= 0 && j < W * H && dist[j] == Int.max { dist[j] = d; next.append(j) } }
    frontier = next
}
var nearestBg = [Double](repeating: 80, count: W * H)
for i in 0..<(W * H) where dist[i] >= 1 && dist[i] <= 3 {
    // 가까운 배경 회색 밝기 (5x5 안에서)
    var s = 0.0, n = 0.0
    let x = i % W, y = i / W
    for dy in -3...3 { for dx in -3...3 {
        let xx = x + dx, yy = y + dy
        guard xx >= 0, yy >= 0, xx < W, yy < H, bg[yy * W + xx] else { continue }
        s += Double(lum(yy * W + xx)); n += 1
    }}
    if n > 0 { nearestBg[i] = s / n }
}
for i in 0..<(W * H) {
    if bg[i] { out[i*4] = 0; out[i*4+1] = 0; out[i*4+2] = 0; out[i*4+3] = 0; continue }
    guard dist[i] <= 3 else { continue }
    // 초록처럼 채도가 있는 인물: 채도가 40 이상이면 불투명, 10 이하면 투명
    // 밝은 배경이면 어두운 외곽선도 불투명: 배경 회색보다 어두운 만큼
    let g = nearestBg[i]
    let darkAlpha = light ? (g - Double(lum(i))) / (g * 0.7) : 0
    let alpha = min(1, max(0, Double(chroma(i) - 10) / 30, darkAlpha))
    guard alpha < 1 else { continue }
    if alpha <= 0 { out[i*4] = 0; out[i*4+1] = 0; out[i*4+2] = 0; out[i*4+3] = 0; continue }
    for k in 0..<3 {
        let c = (Double(px[i*4+k]) - (1 - alpha) * g) / alpha
        out[i*4+k] = UInt8(max(0, min(255, c)) * alpha)  // premultiplied
    }
    out[i*4+3] = UInt8(alpha * 255)
}

// 3) 남은(불투명) 영역 중 가장 큰 덩어리만 남긴다 (워터마크 등 떨어진 조각 제거)
var label = [Int](repeating: -1, count: W * H)
var best = (id: -1, size: 0), id = 0
for s in 0..<(W * H) where out[s*4+3] > 0 && label[s] < 0 {
    var size = 0
    var st = [s]
    while let i = st.popLast() {
        guard label[i] < 0, out[i*4+3] > 0 else { continue }
        label[i] = id; size += 1
        let x = i % W, y = i / W
        if x > 0 { st.append(i - 1) }; if x < W - 1 { st.append(i + 1) }
        if y > 0 { st.append(i - W) }; if y < H - 1 { st.append(i + W) }
    }
    if size > best.size { best = (id, size) }
    id += 1
}
var minX = W, minY = H, maxX = 0, maxY = 0
for i in 0..<(W * H) {
    if label[i] != best.id { out[i*4] = 0; out[i*4+1] = 0; out[i*4+2] = 0; out[i*4+3] = 0; continue }
    let x = i % W, y = i / W
    minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
}

// 4) 둘레 여백 2%만 남기고 자른 뒤 축소
let ctx = CGContext(data: &out, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let m = (maxX - minX) / 50
let crop = CGRect(x: max(0, minX - m), y: max(0, minY - m), width: min(W, maxX + m) - max(0, minX - m), height: min(H, maxY + m) - max(0, minY - m))
let cut = ctx.makeImage()!.cropping(to: crop)!
let scale = min(1, Double(maxW) / Double(cut.width))
let ow = Int((Double(cut.width) * scale).rounded()), oh = Int((Double(cut.height) * scale).rounded())
let oc = CGContext(data: nil, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
oc.interpolationQuality = .high
oc.draw(cut, in: CGRect(x: 0, y: 0, width: ow, height: oh))
let d = CGImageDestinationCreateWithURL(URL(fileURLWithPath: a[2]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(d, oc.makeImage()!, nil); CGImageDestinationFinalize(d)
print("crop", crop, "->", ow, oh)
