import AppKit

/// 색 대신 고를 수 있는 특이한 눈. eyeColors에 색("#RRGGBB") 대신 rawValue로 저장된다.
enum SpecialEye: String, CaseIterable {
    case rainbow, star, heart, cat, galaxy

    var title: String {
        switch self {
        case .rainbow: return "무지개"
        case .star: return "별"
        case .heart: return "하트"
        case .cat: return "고양이"
        case .galaxy: return "은하"
        }
    }
}

/// 눈 색을 무작위로 바꾸는 주기 (분)
enum EyeShuffleMode: Int, CaseIterable, Identifiable {
    case off = 0
    case every1Minute = 1
    case every5Minutes = 5
    case every10Minutes = 10

    var id: Int { rawValue }

    var title: String { self == .off ? "끄기" : "\(rawValue)분마다" }
}

/// 캐릭터를 무작위로 바꾸는 주기. 양수는 분 단위.
enum ShuffleMode: Int, CaseIterable, Identifiable {
    case off = 0
    case afterExercise = -1
    case every30Minutes = 30
    case everyHour = 60
    case every3Hours = 180
    case daily = 1440

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .off: return "끄기"
        case .afterExercise: return "눈 운동 끝날 때마다"
        case .every30Minutes: return "30분마다"
        case .everyHour: return "1시간마다"
        case .every3Hours: return "3시간마다"
        case .daily: return "하루마다"
        }
    }
}
