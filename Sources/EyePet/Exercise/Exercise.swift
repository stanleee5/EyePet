import Foundation

enum ExerciseKind: String, Codable, CaseIterable {
    // circle은 예전 "원 그리기"(저장된 설정 호환을 위해 이름 유지) = 오른쪽(시계) 방향
    case leftRight, upDown, circleLeft, circle, farAway, closed

    /// 눈 굴리기 방향: 1 = 시계 방향, -1 = 반시계 방향, 굴리기가 아니면 nil
    var circleDirection: Double? {
        switch self {
        case .circle: return 1
        case .circleLeft: return -1
        default: return nil
        }
    }

    /// 시간 t(초)에서 눈이 볼 방향 (-1...1, 화면 좌표라 y는 아래가 +). 움직이는 운동이 아니면 nil.
    /// 속도는 흔한 눈 운동 안내를 따른다: 좌우·위아래는 천천히 끝까지 가서 잠깐 멈췄다가 반대쪽으로
    /// (이동 1.5초 + 멈춤 1초, 5초에 한 번 왕복), 굴리기는 크고 느린 원을 5초에 한 바퀴.
    func gaze(at t: Double) -> CGSize? {
        switch self {
        case .leftRight: return CGSize(width: Self.sweep(t), height: 0)
        case .upDown: return CGSize(width: 0, height: Self.sweep(t))
        case .circle, .circleLeft:
            let angle = 2 * Double.pi * t / Self.circlePeriod
            return CGSize(width: cos(angle), height: circleDirection! * sin(angle))  // 1이면 시계 방향
        case .farAway, .closed: return nil
        }
    }

    static let sweepMove = 1.5   // 한쪽 끝에서 반대쪽 끝까지
    static let sweepHold = 1.0   // 끝에서 멈춰 있는 시간
    static let circlePeriod = 5.0

    /// -1과 1 사이를 부드럽게 오가며 양 끝에서 잠깐 멈춘다. t = 0은 가운데를 지나는 순간.
    private static func sweep(_ t: Double) -> Double {
        let period = 2 * (sweepMove + sweepHold)
        var p = (t + sweepMove / 2).truncatingRemainder(dividingBy: period)
        if p < 0 { p += period }
        func ease(_ u: Double) -> Double { -cos(Double.pi * u) }  // 0→1 동안 -1→1
        if p < sweepMove { return ease(p / sweepMove) }
        p -= sweepMove
        if p < sweepHold { return 1 }
        p -= sweepHold
        if p < sweepMove { return -ease(p / sweepMove) }
        return -1
    }

    var title: String {
        switch self {
        case .leftRight: return "좌우로 보기"
        case .upDown: return "위아래로 보기"
        case .circleLeft: return "눈 굴리기 (왼쪽 방향)"
        case .circle: return "눈 굴리기 (오른쪽 방향)"
        case .farAway: return "먼 곳 보기"
        case .closed: return "눈 감고 쉬기"
        }
    }

    /// 좁은 곳(미리보기 선택 버튼)에 쓰는 짧은 이름
    var shortTitle: String {
        switch self {
        case .leftRight: return "좌우"
        case .upDown: return "위아래"
        case .circleLeft: return "↺ 굴리기"
        case .circle: return "↻ 굴리기"
        case .farAway: return "먼 곳"
        case .closed: return "눈 감기"
        }
    }

    var detail: String {
        switch self {
        case .leftRight: return "고개는 그대로, 눈만 왼쪽 ↔ 오른쪽"
        case .upDown: return "눈만 위 ↕ 아래로 천천히"
        case .circleLeft: return "시계 반대 방향 ↺ 으로 크게 원을 그려요"
        case .circle: return "시계 방향 ↻ 으로 크게 원을 그려요"
        case .farAway: return "6m 이상 떨어진 곳을 바라봐요"
        case .closed: return "눈을 감고 편하게 쉬어요"
        }
    }
}

struct ExerciseStep: Codable, Equatable, Identifiable {
    var id = UUID()
    var kind: ExerciseKind
    var seconds: Int
    /// 꺼진 단계는 목록에는 남아 있지만 운동할 때 건너뛴다.
    var enabled = true

    init(kind: ExerciseKind, seconds: Int, enabled: Bool = true) {
        self.kind = kind
        self.seconds = seconds
        self.enabled = enabled
    }

    // enabled가 없던 이전 버전 설정도 읽을 수 있도록
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        kind = try c.decode(ExerciseKind.self, forKey: .kind)
        seconds = try c.decode(Int.self, forKey: .seconds)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }
}
