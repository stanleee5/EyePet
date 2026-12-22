import SwiftUI

final class CursorGaze {
    var value: CGSize?
}

struct PetCharacter: View {
    static let baseSize = CGSize(width: 120, height: 104)
    static let bleedTop: CGFloat = 34
    static let bleedBottom: CGFloat = 10
    static let bleedX: CGFloat = 16
    static let clockOrigin = Date()
    static let refreshInterval: TimeInterval = 1.0 / 30

    let mode: PetMode
    let exercise: ExerciseKind?
    var appearance = PetAppearance()
    var scale: CGFloat = 1
    var fixedTime: Double? = nil
    var cursorGaze: CursorGaze? = nil

    static func canvasSize(scale: CGFloat) -> CGSize {
        CGSize(width: (baseSize.width + bleedX * 2) * scale,
               height: (baseSize.height + bleedTop + bleedBottom) * scale)
    }

    var body: some View {
        let size = Self.canvasSize(scale: scale)
        LivePetView(mode: mode, exercise: exercise, appearance: appearance,
                    scale: scale, fixedTime: fixedTime, cursorGaze: cursorGaze)
            .frame(width: size.width, height: size.height)
            .offset(y: (Self.bleedBottom - Self.bleedTop) * scale / 2)
            .allowsHitTesting(false)
            .frame(width: Self.baseSize.width * scale, height: Self.baseSize.height * scale)
            .contentShape(Rectangle())
    }

    struct Motion {
        let bounce: CGFloat
        let breathe: CGFloat
        let stretch: CGFloat
        let wiggle: Double
        let armAngle: Double

        init(mode: PetMode, exercise: ExerciseKind?, motion: CharacterMotion, t: Double) {
            let alerting = mode == .alerting
            let celebrating = mode == .celebrating
            bounce = CGFloat(alerting || celebrating ? -abs(sin(t * (alerting ? 7 : 5))) * 12 : 0)
            let steady = motion.steadyDuringExercise == true && exercise != nil
            breathe = steady ? 1 : CGFloat(1 + sin(t * 2) * 0.02)
            stretch = motion.stretch == true && !steady
                ? (alerting || celebrating ? -0.008 * bounce - 0.05 : CGFloat(0.027 * sin(t * 3)))
                : 0
            wiggle = alerting ? sin(t * 14) * 4 : 0
            armAngle = celebrating ? -140.0 : (alerting ? -60 + sin(t * 14) * 25 : 0)
        }
    }

    static func fitBottom(size: CGSize, in box: CGRect) -> (rect: CGRect, scale: CGFloat) {
        let k = min(box.width / max(1, size.width), box.height / max(1, size.height))
        let w = size.width * k, h = size.height * k
        return (CGRect(x: box.midX - w / 2, y: box.maxY - h, width: w, height: h), k)
    }

    static func pupilOffset(mode: PetMode, exercise: ExerciseKind?, cursorGaze: CursorGaze?, t: Double) -> CGSize {
        if mode == .idle, let gaze = cursorGaze?.value { return gaze }
        if case .exercising = mode, let kind = exercise {
            if let gaze = kind.gaze(at: t) { return gaze }
            if kind == .farAway { return CGSize(width: 0.3, height: -0.5) }
        }
        if mode == .alerting { return CGSize(width: 0, height: -0.6) }
        return CGSize(width: sin(t * 0.7) * 0.6, height: sin(t * 0.45) * 0.3)
    }

    static func eyesClosed(mode: PetMode, exercise: ExerciseKind?, t: Double) -> Bool {
        if exercise == .closed { return true }
        if mode == .alerting || exercise != nil { return false }
        var rem = t.truncatingRemainder(dividingBy: 4)
        if rem < 0 { rem += 4 }
        return rem < 0.14
    }
}
