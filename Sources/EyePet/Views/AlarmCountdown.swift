import SwiftUI

struct AlarmCountdown: View {
    @ObservedObject var state: PetState
    var prefix = ""

    var body: some View {
        TimelineView(.periodic(from: PetCharacter.clockOrigin, by: 1)) { context in
            Text(prefix + formatCountdown(state.secondsUntilAlarm(at: context.date)))
                .monospacedDigit()
        }
    }
}
