import Foundation

enum PetMode: Equatable {
    case idle
    case alerting
    case exercising(step: Int, remaining: Int)
    case awaitingConfirm
    case celebrating

    var isExercising: Bool {
        if case .exercising = self { return true }
        return false
    }

    var withoutProgress: PetMode { isExercising ? .exercising(step: 0, remaining: 0) : self }
}
