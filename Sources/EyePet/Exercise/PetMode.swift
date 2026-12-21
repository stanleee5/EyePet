import Foundation

enum PetMode: Equatable {
    case idle
    case alerting
    case exercising(step: Int, remaining: Int)
    case awaitingConfirm
    case celebrating
}
