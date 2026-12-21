import AppKit
import Combine
import SwiftUI

/// AppKit은 창 위쪽이 메뉴바를 넘지 못하게 막지만 아래쪽은 막지 않는다.
/// 펫 창은 위쪽에 투명한 말풍선 자리가 있어서 이 기본 동작이 맞지 않으므로, 위치 제한은 직접 계산한다.
final class PetPanel: NSPanel {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// 투명 배경에서 첫 클릭부터 버튼이 눌리도록 하는 호스팅 뷰.
final class PetHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 말풍선을 펫 위에 그릴지 아래에 그릴지 (화면 위쪽 끝에서는 아래로).
final class PetPlacement: ObservableObject {
    @Published var bubbleBelow = false
    @Published var petOffsetX: CGFloat = 0
}

/// 펫 창의 위치를 관리한다. 기준점은 "펫 발밑 가운데"이고, 펫 자체가 항상 화면 안에 있도록 맞춘다.
final class PetWindowController {
    let panel: PetPanel
    let placement = PetPlacement()

    private let characters: CharacterStore
    private var anchor: NSPoint
    private var dragStart: (mouse: NSPoint, anchor: NSPoint)?
    private var cancellables = Set<AnyCancellable>()

    private enum Keys {
        static let anchorX = "petAnchorX"
        static let anchorY = "petAnchorY"
        static let legacyFrame = "EyePetWindow"  // 이전 버전의 창 위치 자동 저장 이름
    }

    init(characters: CharacterStore) {
        self.characters = characters
        panel = PetPanel(
            contentRect: NSRect(origin: .zero, size: PetLayout.windowSize(scale: characters.scale)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false

        anchor = Self.loadAnchor(panel: panel)

        characters.$scale
            .dropFirst()
            .sink { [weak self] _ in DispatchQueue.main.async { self?.layout() } }  // 새 값이 반영된 뒤에 계산
            .store(in: &cancellables)
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.layout()  // 모니터 연결/해제 시 화면 안으로 다시 맞춤
        }
    }

    func setContent<Content: View>(_ view: Content) {
        let hostingView = PetHostingView(rootView: view)
        // SwiftUI가 창 크기를 바꾸면 AppKit은 창 위쪽을 고정해서 펫이 위아래로 움직인다. 창 크기는 layout()에서만 바꾼다.
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        layout()
    }

    // MARK: - 드래그

    func dragChanged() {
        let mouse = NSEvent.mouseLocation
        if dragStart == nil { dragStart = (mouse, anchor) }
        guard let start = dragStart else { return }
        anchor = NSPoint(x: start.anchor.x + mouse.x - start.mouse.x, y: start.anchor.y + mouse.y - start.mouse.y)
        layout()
    }

    func dragEnded() {
        dragStart = nil
        UserDefaults.standard.set(Double(anchor.x), forKey: Keys.anchorX)
        UserDefaults.standard.set(Double(anchor.y), forKey: Keys.anchorY)
    }

    // MARK: - 배치

    func layout() {
        let result = PetLayout.placement(
            anchor: anchor, scale: characters.scale, visibleFrame: screen(for: anchor)?.visibleFrame
        )
        anchor = result.anchor
        if placement.bubbleBelow != result.bubbleBelow { placement.bubbleBelow = result.bubbleBelow }
        if placement.petOffsetX != result.petOffsetX { placement.petOffsetX = result.petOffsetX }
        panel.setFrame(result.frame, display: true)
    }

    /// 기준점이 있는 화면. 화면 사이 빈 공간이면 마우스가 있는 화면.
    private func screen(for point: NSPoint) -> NSScreen? {
        NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
            ?? NSScreen.main
    }

    private static func loadAnchor(panel: NSPanel) -> NSPoint {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Keys.anchorX) != nil {
            return NSPoint(x: defaults.double(forKey: Keys.anchorX), y: defaults.double(forKey: Keys.anchorY))
        }
        // 이전 버전은 창 프레임을 저장했으므로 (말풍선이 위에 있는) 창의 아래 가운데가 펫 발밑이다.
        if panel.setFrameUsingName(Keys.legacyFrame) {
            NSWindow.removeFrame(usingName: Keys.legacyFrame)
            let point = NSPoint(x: panel.frame.midX, y: panel.frame.minY)
            defaults.set(Double(point.x), forKey: Keys.anchorX)
            defaults.set(Double(point.y), forKey: Keys.anchorY)
            return point
        }
        let visible = NSScreen.main?.visibleFrame ?? .zero
        return NSPoint(x: visible.maxX - 150, y: visible.minY)
    }
}
