import AppKit

/// 캐릭터 폴더 안의 이미지 파일 이름(확장자 제외)과 펫 상태의 대응.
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
    let id: String  // 폴더 이름
    let group: String?
    let folder: URL
    let files: [PetPose: URL]
    let thumbnail: NSImage?
}

/// 기본 캐릭터면 sprite가 nil.
struct PetAppearance {
    var sprite: Sprite?
    var liveEyes: LiveEyes?
    /// 평소에 가끔 눈 깜빡일 때 보여줄 이미지 (closed)
    var blink: Sprite?
    /// 고정된 액자(창문 등). 있으면 캐릭터는 이 안에서만 움직인다.
    var frame: FrameLayers?
    /// 사용자가 고른 눈 색 ("#RRGGBB"). nil이면 캐릭터 원래 색.
    var eyeColor: String?
}
