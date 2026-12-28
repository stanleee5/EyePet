import AppKit
import Testing
@testable import EyePet

@MainActor
struct CharacterStoreTests {
    private let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private static let artwork = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Characters")
    private var library: CharacterLibrary {
        CharacterLibrary(root: base.appendingPathComponent("user"),
                         bundled: base.appendingPathComponent("bundled"))
    }

    private func add(_ name: String, to root: URL, width: Int = 2) throws {
        let folder = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let image = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: 2,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let data = try #require(image.representation(using: .png, properties: [:]))
        try data.write(to: folder.appendingPathComponent("idle.png"))
    }

    @Test func petAndPreviewsShare30FPS() {
        #expect(PetCharacter.refreshInterval == 1.0 / 30)
    }

    @Test func clockFollowsWindowVisibilityAndFixedTime() {
        final class TestWindow: NSWindow {
            var visibleForTest = false
            override var occlusionState: NSWindow.OcclusionState { visibleForTest ? .visible : [] }
            func setVisibility(_ visible: Bool) {
                visibleForTest = visible
                NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: self)
            }
        }
        _ = NSApplication.shared
        let window = TestWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 200),
                                styleMask: .borderless, backing: .buffered, defer: true)
        let view = PetLayerHostView()
        let clock = PetAnimationClock.shared
        window.contentView = view
        view.configure(mode: .idle, exercise: nil, appearance: PetAppearance(), scale: 1, cursorGaze: nil)
        #expect(!clock.isRunning)
        window.setVisibility(true)
        #expect(clock.isRunning)
        window.setVisibility(false)
        #expect(!clock.isRunning)
        window.setVisibility(true)
        #expect(clock.isRunning)
        view.configure(mode: .idle, exercise: nil, appearance: PetAppearance(), scale: 1, fixedTime: 1, cursorGaze: nil)
        #expect(!clock.isRunning)
        window.contentView = nil
    }

    @Test func directionChangesReuseLayersAndUpdateGaze() throws {
        let size = PetCharacter.canvasSize(scale: 1)
        let view = PetLayerHostView(frame: NSRect(origin: .zero, size: size))
        func configure(_ exercise: ExerciseKind) {
            view.configure(mode: .exercising(step: 0, remaining: 5), exercise: exercise,
                           appearance: PetAppearance(), scale: 1, fixedTime: 1, cursorGaze: nil)
        }
        configure(.leftRight)
        let body = try #require(view.layer?.sublayers?.last)
        let arm = try #require(body.sublayers?.first)
        let horizontal = try #require(view.snapshot(backingScale: 2)?.dataProvider?.data)
        configure(.upDown)
        #expect(body.sublayers?.first === arm)
        let vertical = try #require(view.snapshot(backingScale: 2)?.dataProvider?.data)
        #expect(!CFEqual(horizontal, vertical))
        configure(.farAway)
        #expect(body.sublayers?.first !== arm)
    }

    @Test func ordinaryFolderNamedLikeSnailUsesOrdinaryMotion() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try add("blue-snail", to: library.root)
        let store = CharacterStore(library: library, defaults: MemoryDefaults())
        store.selectedID = "blue-snail"
        await store.waitForAssets()
        let appearance = store.appearance(for: .idle)
        #expect(appearance.sprite != nil)
        #expect(appearance.motion.restTransition != true)
        #expect(appearance.motion.cursorCenterY == nil)
    }

    @Test func groupsSortBeforeNaturalNamesAndRespectUserOverrides() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let bundled = try #require(library.bundled)
        for name in ["EdgeRunner/z", "MapleStory/pet10", "MapleStory/pet2", "MapleStory/pet1"] {
            try add(name, to: bundled)
        }
        try add("aaa", to: library.root)
        try add("pet1", to: library.root)
        let items = library.characters()
        #expect(items.map(\.id) == ["z", "pet1", "pet2", "pet10", "aaa"])
        #expect(items.map(\.group) == ["EdgeRunner", "MapleStory", "MapleStory", "MapleStory", nil])
        #expect(items[1].folder.deletingLastPathComponent().lastPathComponent == "user")
    }

    @Test func bundledCharactersHaveSourceGroups() throws {
        let items = CharacterLibrary(root: base, bundled: Self.artwork).characters()
        #expect(items.map(\.id) == ["david", "lucy", "arthur-morgan", "link", "blue-snail", "orange-mushroom",
                                  "slime", "pepe", "pepe-bookers", "pepe-medovina", "homer", "homer-donut"])
        #expect(items.map(\.group) == ["EdgeRunner", "EdgeRunner", "Games", "Games", "MapleStory", "MapleStory",
                                     "MapleStory", "Meme", "Meme", "Meme", "Simpsons", "Simpsons"])
    }

    @Test func restoresRenamedCharacterPreferences() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let defaults = MemoryDefaults()
        defaults.set("파란달팽이", forKey: "selectedCharacter")
        defaults.set(["슬라임"], forKey: "shuffleExcludedCharacters")
        defaults.set(["파란달팽이": "#26C6DA"], forKey: "eyeColors")
        try add("MapleStory/blue-snail", to: library.root)
        try add("MapleStory/slime", to: library.root)
        let store = CharacterStore(library: library, defaults: defaults)
        #expect(store.selectedID == "blue-snail")
        #expect(store.eyeColor == "#26C6DA")
        #expect(store.excludedCharacters == ["slime"])
    }

    @Test func userOverrideAndRefresh() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let bundled = try #require(library.bundled)
        try add("one", to: bundled)
        try add("one", to: library.root, width: 4)
        try add("two", to: bundled)
        let store = CharacterStore(library: library, defaults: MemoryDefaults())
        #expect(store.characters.map(\.id) == ["one", "two"])
        store.selectedID = "two"
        store.selectedID = "one"
        await store.waitForAssets()
        #expect(store.appearance(for: .alert).sprite?.aspect == 2)
        try FileManager.default.removeItem(at: library.root.appendingPathComponent("one"))
        store.reload()
        await store.waitForAssets()
        #expect(store.appearance(for: .idle).sprite?.aspect == 1)
        store.selectedID = ""
        #expect(store.appearance(for: .idle).sprite == nil)
    }

    @Test func thumbnailIsDownsampledAndUnreadableImagesAreSkipped() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try add("wide", to: library.root, width: 1000)
        try add("broken", to: library.root)
        try Data("not an image".utf8).write(to: library.root.appendingPathComponent("broken/idle.png"))
        let characters = library.characters()
        #expect(characters.map(\.id) == ["wide"])
        let image = try #require(await characters.first?.thumbnail.image())
        #expect(image.width == 128)
    }

    @Test func failedLoadClearsPreviousSpriteAndCanRetry() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try add("first", to: library.root)
        try add("second", to: library.root)
        let store = CharacterStore(library: library, defaults: MemoryDefaults())
        store.selectedID = "first"
        await store.waitForAssets()
        #expect(store.appearance(for: .idle).sprite != nil)

        try FileManager.default.removeItem(at: library.root.appendingPathComponent("second"))
        store.selectedID = "second"
        await store.waitForAssets()
        #expect(store.appearance(for: .idle).sprite == nil)

        try add("second", to: library.root, width: 6)
        store.selectedID = "second"
        await store.waitForAssets()
        #expect(store.appearance(for: .idle).sprite?.aspect == 3)
    }

    @Test func automaticShuffleAndExclusions() throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try add("one", to: library.root)
        try add("two", to: library.root)
        let defaults = MemoryDefaults()
        defaults.set(9.0, forKey: "petScale")
        let store = CharacterStore(library: library, defaults: defaults)
        #expect(store.scale == 4)
        #expect(store.nextAutomaticShuffle == nil)
        store.shuffleMode = .afterExercise
        store.excludedCharacters = ["two"]
        store.exerciseCompleted()
        #expect(store.selectedID == "one")
        #expect(store.nextAutomaticShuffle == nil)
        store.eyeShuffleMode = .every1Minute
        let next = try #require(store.nextAutomaticShuffle)
        #expect((55...61).contains(next.timeIntervalSinceNow))
        store.shuffleMode = .everyHour
        #expect(store.nextAutomaticShuffle == next)
        store.eyeShuffleMode = .off
        #expect(try #require(store.nextAutomaticShuffle) > next)
        store.shuffleMode = .off
        #expect(store.nextAutomaticShuffle == nil)
        store.excludedEyes = Set(CharacterStore.eyeOptions).subtracting(["star"])
        store.shuffleEyes()
        #expect(store.eyeColor == "star")
        let restored = CharacterStore(library: library, defaults: defaults)
        #expect(restored.selectedID == "one")
        #expect(restored.eyeColor == "star")
        #expect(restored.excludedCharacters == ["two"])
    }

    @Test func removedSelectionFallsBackToDefaultAndPreservesPreferences() {
        defer { try? FileManager.default.removeItem(at: base) }
        let defaults = MemoryDefaults()
        defaults.set("missing", forKey: "selectedCharacter")
        defaults.set(["missing": "star"], forKey: "eyeColors")
        let store = CharacterStore(library: library, defaults: defaults)
        #expect(store.selectedID == CharacterStore.defaultID)
        #expect(defaults.string(forKey: "selectedCharacter") == CharacterStore.defaultID)
        #expect(store.appearance(for: .idle).sprite == nil)
        #expect(store.eyeColors["missing"] == "star")
    }

    @Test func motionAndCursorTrackingFollowAssetsAcrossFolderRenames() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        for (name, alias) in [("slime", "spring"), ("blue-snail", "shell")] {
            try FileManager.default.copyItem(at: Self.artwork.appendingPathComponent("MapleStory").appendingPathComponent(name),
                                             to: base.appendingPathComponent(alias))
        }
        let store = CharacterStore(library: CharacterLibrary(root: base, bundled: nil), defaults: MemoryDefaults())
        let size = PetCharacter.canvasSize(scale: 1)
        for id in ["spring", "shell"] {
            store.selectedID = id
            #expect(store.appearance(for: .idle).sprite != nil)
            await store.waitForAssets()
            let idle = store.appearance(for: .idle)
            let thumbnail = try #require(await store.selected?.thumbnail.image())
            #expect(thumbnail.width == 128)
            #expect(idle.motion.cursorCenterY == (id == "spring" ? 57 : 29))
            #expect(store.appearance(for: .closed).motion == idle.motion)
            let exercise = PetCharacter.Motion(mode: .exercising(step: 0, remaining: 5),
                                               exercise: .circle, motion: idle.motion, t: 1)
            #expect(exercise.breathe == 1 && exercise.stretch == 0)
            let gaze = CursorGaze()
            let view = PetLayerHostView(frame: NSRect(origin: .zero, size: size))
            view.configure(mode: .idle, exercise: nil, appearance: idle, scale: 1, fixedTime: 1, cursorGaze: gaze)
            func frame(_ x: CGFloat) throws -> CFData {
                gaze.value = CGSize(width: x, height: 0)
                view.step(t: 1)
                return try #require(view.snapshot(backingScale: 2)?.dataProvider?.data)
            }
            let left = try frame(-1)
            let right = try frame(1)
            #expect(!CFEqual(left, right))
        }
    }

    @Test func slimeLoadsWithStarEyesAndExpressions() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let store = CharacterStore(library: CharacterLibrary(root: base, bundled: Self.artwork), defaults: MemoryDefaults())
        store.selectedID = "slime"
        await store.waitForAssets()
        let idle = store.appearance(for: .idle)
        #expect(idle.motion.stretch == true)
        #expect(idle.liveEyes?.config.tintSockets == true)
        #expect(idle.motion.cursorCenterY == 57)
        #expect(idle.blink != nil)
        let eyes = try #require(idle.liveEyes)
        #expect(eyes.pupilImages.count == 2)
        let tinted = eyes.tinted("#8B5A2B")
        #expect(tinted.pupilImages[0] === eyes.pupilImages[0])
        let sockets = NSBitmapImageRep(cgImage: eyes.base)
        let mask = NSBitmapImageRep(cgImage: eyes.mask)
        for (i, eye) in eyes.config.eyes.enumerated() {
            let x = Int(eye.x), y = Int(eye.y)
            let center = try #require(sockets.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
            #expect(center.redComponent < 0.05 && center.greenComponent < 0.05)
            #expect(mask.colorAt(x: x, y: y)?.alphaComponent == 1)
            #expect(mask.colorAt(x: x + 48, y: y)?.alphaComponent == 0)
            let pupil = try #require(eyes.pupilImages[i])
            let star = NSBitmapImageRep(cgImage: pupil)
            for dy in -3...3 {
                for dx in -3...3 {
                    let centerX = i == 0 ? 18 : pupil.width / 2
                    let centerY = i == 0 ? 21 : pupil.height / 2
                    let pixel = try #require(star.colorAt(x: centerX + dx, y: centerY + dy))
                    #expect(pixel.alphaComponent > 0.8)
                }
            }
            #expect(eye.rangeX <= 10 && eye.rangeY <= 10)
            #expect(Double(pupil.width) / 2 + eye.rangeX < (i == 0 ? 36 : 43))
        }
        #expect(store.appearance(for: .exercise).liveEyes != nil)
        #expect(store.appearance(for: .closed).sprite === idle.blink)
        #expect(store.appearance(for: .done).sprite !== idle.sprite)
        let face = try #require(idle.sprite?.frames.first)
        let bitmap = NSBitmapImageRep(cgImage: face)
        #expect(bitmap.colorAt(x: 450, y: 100)?.alphaComponent == 0)
        #expect(bitmap.colorAt(x: 470, y: 230)?.alphaComponent == 1)
    }

    @Test func blueSnailKeepsPupilsInsideEyesAndBlinksSeparatelyFromRest() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let store = CharacterStore(library: CharacterLibrary(root: base, bundled: Self.artwork), defaults: MemoryDefaults())
        store.selectedID = "blue-snail"
        await store.waitForAssets()
        let idle = store.appearance(for: .idle)
        #expect(idle.motion.restTransition == true)
        #expect(idle.motion.cursorCenterY == 29)
        let live = try #require(idle.liveEyes)
        #expect(live.config.eyes.count == 2)
        let mask = NSBitmapImageRep(cgImage: live.mask)
        let face = NSBitmapImageRep(cgImage: live.base)
        for eye in live.config.eyes {
            for degree in 0..<360 {
                let angle = Double(degree) * .pi / 180
                let x = Int(eye.x + eye.rangeX * cos(angle))
                let y = Int(eye.y + eye.rangeY * sin(angle))
                #expect(mask.colorAt(x: x, y: y)?.alphaComponent == 1)
                if degree.isMultiple(of: 90) {
                    let edgeX = x + Int(live.config.pupilRadius * cos(angle))
                    let edgeY = y + Int(live.config.pupilRadius * sin(angle))
                    #expect(mask.colorAt(x: edgeX, y: edgeY)?.alphaComponent == 0)
                }
            }
            let color = try #require(face.colorAt(x: Int(eye.x) - 25, y: Int(eye.y))?.usingColorSpace(.sRGB))
            // 눈꺼풀의 그림자 아래에도 원래의 검은 동공이 남지 않아야 한다.
            #expect(min(color.redComponent, color.greenComponent, color.blueComponent) > 0.78)
            #expect(live.config.irisRadius == 71)
        }
        let blink = try #require(idle.blink)
        let rest = try #require(store.appearance(for: .closed).sprite)
        #expect(rest !== blink)
        #expect(rest !== idle.sprite)
        #expect(store.appearance(for: .done).sprite !== rest)
    }

    @Test func slimeNeverShowsDefaultDuringSelectionOrReload() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let store = CharacterStore(library: CharacterLibrary(root: base, bundled: Self.artwork), defaults: MemoryDefaults())
        store.selectedID = "slime"
        #expect(store.appearance(for: .idle).sprite != nil)
        store.selectedID = "blue-snail"
        await store.waitForAssets()
        store.selectedID = "slime"
        #expect(store.appearance(for: .idle).sprite?.frames.first?.width == 224)
        store.reload()
        #expect(store.appearance(for: .idle).sprite != nil)
        await store.waitForAssets()
        #expect(store.appearance(for: .idle).liveEyes?.pupilImages.count == 2)
        store.selectedID = CharacterStore.defaultID
        #expect(store.appearance(for: .idle).sprite == nil)
    }

    @Test func liveEyesPrecomputesCroppedMaskAndStyle() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let store = CharacterStore(library: CharacterLibrary(root: base, bundled: Self.artwork), defaults: MemoryDefaults())
        store.selectedID = "lucy"
        await store.waitForAssets()
        let eyes = try #require(store.appearance(for: .idle).liveEyes)
        #expect(eyes.maskRect.width < CGFloat(eyes.mask.width))
        #expect(eyes.maskRect.height < CGFloat(eyes.mask.height))
        #expect(eyes.maskCrop.width == Int(eyes.maskRect.width))
        #expect(eyes.maskCrop.height == Int(eyes.maskRect.height))
        #expect(eyes.style.special == nil)

        let tinted = eyes.tinted("heart")
        #expect(tinted.style.special == .heart)
        let colored = eyes.tinted("#1E88E5")
        #expect(colored.style.special == nil)
        #expect(colored.style.irisGradient != nil)
    }

    @Test func livePetLayerHostRendersFlippedWithoutClipping() async throws {
        defer { try? FileManager.default.removeItem(at: base) }
        let store = CharacterStore(library: CharacterLibrary(root: base, bundled: Self.artwork), defaults: MemoryDefaults())

        let cases: [(String, String?, PetMode, ExerciseKind?)] = [
            ("", nil, .idle, nil),
            ("", "star", .alerting, nil),
            ("lucy", "heart", .alerting, nil),
            ("pepe", "#1E88E5", .idle, nil),
            ("slime", "#26C6DA", .idle, nil),
            ("blue-snail", nil, .idle, nil),
            ("blue-snail", nil, .exercising(step: 0, remaining: 5), .closed),
        ]

        let scale: CGFloat = 1
        let size = PetCharacter.canvasSize(scale: scale)

        for (id, eyeColor, mode, exercise) in cases {
            store.selectedID = id
            store.eyeColor = eyeColor
            await store.waitForAssets()
            let view = PetLayerHostView(frame: NSRect(origin: .zero, size: size))
            let pose = PetPose.pose(for: mode, exercise: exercise)
            view.configure(mode: mode, exercise: exercise, appearance: store.appearance(for: pose),
                           scale: scale, fixedTime: 1.5, cursorGaze: nil, backingScaleOverride: 1)
            #expect(view.isFlipped)
            #expect(view.layer?.isGeometryFlipped == true)

            let image = try #require(view.snapshot(backingScale: 1))
            let rep = NSBitmapImageRep(cgImage: image)
            let pw = rep.pixelsWide
            func maxAlpha(row: Int) -> CGFloat {
                var peak: CGFloat = 0
                for x in 0..<pw {
                    let a = rep.colorAt(x: x, y: row)?.alphaComponent ?? 0
                    if a > peak { peak = a }
                }
                return peak
            }
            let shadowRow = Int(PetCharacter.bleedTop + PetCharacter.baseSize.height / 2 + 46)
            #expect(maxAlpha(row: shadowRow) > 0.08, "그림자가 아래쪽에 정상 렌더링되어야 한다: \(id)")
            #expect(maxAlpha(row: 2) == 0, "맨 위 여백은 비어 있어야 한다: \(id)")
        }
    }
}
