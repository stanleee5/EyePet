import Foundation
import Testing
@testable import EyePet

@MainActor
struct PetLayoutTests {
    @Test func testBothEdgesKeepWindowAndPetInsideEachDisplay() {
        for visible in [
            CGRect(x: 0, y: 24, width: 1440, height: 900),
            CGRect(x: -1920, y: -200, width: 1920, height: 1080),
            CGRect(x: 1440, y: 400, width: 1280, height: 800),
        ] {
            for scale in [0.25, 0.5, 1.0, 2.0, 4.0] {
                for x in [visible.minX, visible.maxX] {
                    let result = PetLayout.placement(
                        anchor: CGPoint(x: x, y: visible.minY),
                        scale: scale, visibleFrame: visible
                    )
                    let halfPetWidth = PetCharacter.baseSize.width * scale / 2
                    #expect(result.frame.minX >= visible.minX)
                    #expect(result.frame.maxX <= visible.maxX)
                    let petCenter = result.frame.midX + result.petOffsetX
                    #expect(abs(petCenter - result.anchor.x) <= 0.001)
                    #expect(petCenter - halfPetWidth >= visible.minX)
                    #expect(petCenter + halfPetWidth <= visible.maxX)
                    let expectedCenter = x == visible.minX
                        ? visible.minX + halfPetWidth : visible.maxX - halfPetWidth
                    #expect(abs(petCenter - expectedCenter) <= 0.001)
                }
            }
        }
    }

    @Test func testCenterPlacementDoesNotMovePetRelativeToBubble() {
        let visible = CGRect(x: 0, y: 24, width: 1440, height: 900)
        let anchor = CGPoint(x: visible.midX, y: visible.minY)
        let result = PetLayout.placement(anchor: anchor, scale: 1, visibleFrame: visible)

        #expect(result.anchor == anchor)
        #expect(result.petOffsetX == 0)
        #expect(!result.bubbleBelow)
    }

    @Test func testTopEdgeMovesBubbleBelowWhilePreservingPetPosition() {
        let visible = CGRect(x: -1440, y: 24, width: 1440, height: 900)
        let result = PetLayout.placement(
            anchor: CGPoint(x: visible.minX, y: visible.maxY), scale: 0.25, visibleFrame: visible
        )
        #expect(result.bubbleBelow)
        #expect(result.frame.maxY <= visible.maxY)
        #expect(result.frame.minY >= visible.minY)
        #expect(result.anchor.y == visible.maxY - PetCharacter.baseSize.height * 0.25)
    }
}
