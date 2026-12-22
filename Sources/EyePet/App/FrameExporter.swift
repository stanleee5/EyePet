import AppKit

@MainActor
enum FrameExporter {
    static func render(characters: CharacterStore, to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let scenes: [(String, PetMode, ExerciseKind?)] = [
            ("closed", .exercising(step: 0, remaining: 0), .closed), ("happy", .celebrating, nil),
            ("idle", .idle, nil), ("alert", .alerting, nil), ("circle", .exercising(step: 0, remaining: 0), .circle),
        ]
        let scale: CGFloat = 3
        let backingScale: CGFloat = 2
        let size = PetCharacter.canvasSize(scale: scale)
        for (name, mode, exercise) in scenes {
            let appearance = characters.appearance(for: PetPose.pose(for: mode, exercise: exercise))
            let view = PetLayerHostView(frame: NSRect(origin: .zero, size: size))
            view.configure(mode: mode, exercise: exercise, appearance: appearance,
                           scale: scale, fixedTime: 1000, cursorGaze: nil, backingScaleOverride: backingScale)
            for frame in 0..<12 {
                view.step(t: 1000 + Double(frame) * 0.35)
                guard let image = view.snapshot(backingScale: backingScale) else { continue }
                let rep = NSBitmapImageRep(cgImage: image)
                try? rep.representation(using: .png, properties: [:])?
                    .write(to: dir.appendingPathComponent(String(format: "%@_%02d.png", name, frame)))
            }
        }
    }
}
