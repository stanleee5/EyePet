import AppKit

enum PetPose: String, CaseIterable {
    case idle, alert, exercise, closed, done

    static func pose(for mode: PetMode, exercise: ExerciseKind?) -> PetPose {
        switch mode {
        case .idle: return .idle
        case .alerting: return .alert
        case .exercising: return exercise == .closed ? .closed : .exercise
        case .awaitingConfirm, .celebrating: return .done
        }
    }
}

struct CharacterInfo: Identifiable {
    let id: String
    let group: String?
    let folder: URL
    let files: [PetPose: URL]
    let thumbnail: CharacterThumbnail
}

struct CharacterMotion: Decodable, Equatable {
    var cursorCenterY: CGFloat?
    var stretch: Bool?
    var steadyDuringExercise: Bool?
    var restTransition: Bool?
}

/// 기본 캐릭터면 sprite가 nil.
struct PetAppearance {
    let motion: CharacterMotion
    let sprite: Sprite?
    let liveEyes: LiveEyes?
    /// 평소에 가끔 눈 깜빡일 때 보여줄 이미지 (closed)
    let blink: Sprite?
    /// 고정된 액자(창문 등). 있으면 캐릭터는 이 안에서만 움직인다.
    let frame: FrameLayers?
    /// 사용자가 고른 눈 색 ("#RRGGBB"). nil이면 캐릭터 원래 색.
    let eyeColor: String?
    let specialEye: SpecialEye?
    let resolvedEyeColor: CGColor?
    let shadowOffsetX: CGFloat

    init(motion: CharacterMotion = CharacterMotion(), sprite: Sprite? = nil, liveEyes: LiveEyes? = nil,
         blink: Sprite? = nil, frame: FrameLayers? = nil, eyeColor: String? = nil) {
        self.motion = motion
        self.sprite = sprite
        self.liveEyes = liveEyes
        self.blink = blink
        self.frame = frame
        self.eyeColor = eyeColor
        let special = eyeColor.flatMap(SpecialEye.init)
        self.specialEye = special
        self.resolvedEyeColor = special == nil ? eyeColor.map { CGColor.hex($0) } : nil
        if frame == nil, let sprite {
            self.shadowOffsetX = (sprite.footCenter - 0.5) * min(112, 98 * sprite.aspect)
        } else {
            self.shadowOffsetX = 0
        }
    }
}
