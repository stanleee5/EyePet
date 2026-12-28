import Foundation
import ImageIO

let input = URL(fileURLWithPath: "tools/artwork/originals", isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func read(_ name: String) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(input.appendingPathComponent(name) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return image
}

func write(_ name: String, layers: [String: CGImage], config: [String: Any]) throws {
    let folder = output.appendingPathComponent(name, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var images = layers
    if let idle = layers["idle.png"] {
        let width = 224
        let height = Int((Double(idle.height * width) / Double(idle.width)).rounded())
        guard let context = CGContext.rgba(width: width, height: height) else { throw CocoaError(.fileWriteUnknown) }
        context.interpolationQuality = .high
        context.draw(idle, in: CGRect(x: 0, y: 0, width: width, height: height))
        images["preview.png"] = context.makeImage()
    }
    for (file, image) in images {
        let url = folder.appendingPathComponent(file)
        guard let target = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(target, image, nil)
        guard CGImageDestinationFinalize(target) else { throw CocoaError(.fileWriteUnknown) }
    }
    let json = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys])
    try (json + Data([10])).write(to: folder.appendingPathComponent("eyes.json"))
}

guard let slime = try SlimeAtlas(original: read("slime.atlas.png")),
      let snail = try SnailAtlas(image: read("snail.png"), shell: read("shell.png")) else {
    fatalError("원화 크기와 레이어 생성 결과를 확인하세요.")
}
try write("slime", layers: slime.layers, config: slime.config)
try write("blue-snail", layers: snail.layers, config: snail.config)
