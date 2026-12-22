import CoreGraphics
import Foundation

/// 처음 표시할 때 백그라운드에서 타일 크기로 줄여 읽고 결과를 재사용한다.
@MainActor
final class CharacterThumbnail {
    nonisolated private static let maxPixels = 128
    nonisolated let previewURL: URL?
    private let folder: URL
    private let idle: URL
    private lazy var task = Task.detached(priority: .userInitiated) { [folder, idle, previewURL] in
        let preview = previewURL.flatMap { Sprite.downsampled($0, maxPixels: Self.maxPixels) }
        return Self.render(folder: folder, idle: idle, preview: preview)
    }

    nonisolated init(folder: URL, idle: URL, previewURL: URL?) {
        self.previewURL = previewURL
        self.folder = folder
        self.idle = idle
    }

    func image() async -> CGImage? { await task.value }

    nonisolated private static func render(folder: URL, idle: URL, preview: CGImage?) -> CGImage? {
        guard let person = preview ?? Sprite.downsampled(idle, maxPixels: maxPixels) else { return nil }
        guard let back = Sprite.downsampled(folder.appendingPathComponent("frame_back.png"), maxPixels: maxPixels),
              let front = Sprite.downsampled(folder.appendingPathComponent("frame_front.png"), maxPixels: maxPixels),
              let context = CGContext.rgba(width: back.width, height: back.height) else { return person }
        let rect = CGRect(x: 0, y: 0, width: back.width, height: back.height)
        for layer in [back, person, front] { context.draw(layer, in: rect) }
        return context.makeImage()
    }
}
