import SwiftUI

@MainActor
enum FrameExporter {
    static func render(characters: CharacterStore, to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scenes: [(String, PetMode, ExerciseKind?)] = [
            ("idle", .idle, nil), ("alert", .alerting, nil), ("circle", .exercising(step: 0, remaining: 0), .circle),
        ]
        for (name, mode, exercise) in scenes {
            let appearance = characters.appearance(for: PetPose.pose(for: mode, exercise: exercise))
            for frame in 0..<12 {
                let t = 1000 + Double(frame) * 0.35
                let renderer = ImageRenderer(content: PetCharacter(mode: mode, exercise: exercise, appearance: appearance,
                                                                    scale: 3, fixedTime: t))
                renderer.scale = 2
                guard let image = renderer.cgImage else { continue }
                let rep = NSBitmapImageRep(cgImage: image)
                try? rep.representation(using: .png, properties: [:])?
                    .write(to: dir.appendingPathComponent(String(format: "%@_%02d.png", name, frame)))
            }
        }
    }
}
