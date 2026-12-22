import Foundation

enum PetLayout {
    static let bubbleWidth: CGFloat = 260

    struct Placement {
        let anchor: CGPoint
        let frame: CGRect
        let bubbleBelow: Bool
        var petOffsetX: CGFloat { anchor.x - frame.midX }
    }

    private static let bubbleSpace: CGFloat = 190

    static func windowSize(scale: Double) -> CGSize {
        CGSize(width: max(bubbleWidth, PetCharacter.baseSize.width * scale + 40),
               height: bubbleSpace + PetCharacter.baseSize.height * scale)
    }

    static func placement(anchor: CGPoint, scale: Double, visibleFrame: CGRect?) -> Placement {
        let petSize = CGSize(width: PetCharacter.baseSize.width * scale,
                             height: PetCharacter.baseSize.height * scale)
        let size = windowSize(scale: scale)
        var anchor = anchor
        var below = false
        if let visible = visibleFrame {
            anchor.x = min(max(anchor.x, visible.minX + petSize.width / 2), visible.maxX - petSize.width / 2)
            anchor.y = min(max(anchor.y, visible.minY), visible.maxY - petSize.height)
            below = anchor.y + petSize.height + bubbleSpace > visible.maxY
        }

        var originX = anchor.x - size.width / 2
        if let visible = visibleFrame {
            // 말풍선이 창 중앙에 있으므로 창 전체를 화면 안에 놓는다.
            originX = min(max(originX, visible.minX), visible.maxX - size.width)
        }
        return Placement(
            anchor: anchor,
            frame: CGRect(x: originX, y: below ? anchor.y - bubbleSpace : anchor.y,
                          width: size.width, height: size.height),
            bubbleBelow: below
        )
    }
}
