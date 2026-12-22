import AppKit
import QuartzCore

func withoutAnimation(_ body: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    body()
    CATransaction.commit()
}

@MainActor
final class PetAnimationClock {
    static let shared = PetAnimationClock()

    private let views = NSHashTable<PetLayerHostView>.weakObjects()
    private var timer: Timer?
    var isRunning: Bool { timer != nil }

    func register(_ view: PetLayerHostView) {
        views.add(view)
        startIfNeeded()
    }

    func unregister(_ view: PetLayerHostView) {
        views.remove(view)
        if views.allObjects.isEmpty { stop() }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func startIfNeeded() {
        guard timer == nil else { return }
        let interval = PetCharacter.refreshInterval
        let now = Date().timeIntervalSinceReferenceDate
        let phase = (now - PetCharacter.clockOrigin.timeIntervalSinceReferenceDate).truncatingRemainder(dividingBy: interval)
        let delay = phase >= 0 ? interval - phase : -phase
        let t = Timer(fire: Date(timeIntervalSinceReferenceDate: now + delay), interval: interval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.002
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func tick() {
        let active = views.allObjects
        guard !active.isEmpty else { stop(); return }
        let now = Date.timeIntervalSinceReferenceDate
        withoutAnimation {
            for view in active { view.step(t: now) }
        }
    }
}
