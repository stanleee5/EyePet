import AppKit
import Testing
@testable import EyePet

@MainActor
struct CharacterStoreTests {
    private let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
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
}
