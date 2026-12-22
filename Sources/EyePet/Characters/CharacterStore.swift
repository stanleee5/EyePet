import AppKit

final class CharacterStore: ObservableObject {
    static let defaultID = ""
    static let scaleRange = 0.25...4.0
    static let defaultScale = 1.0
    /// 눈 색 고르기·셔플에 쓰는 보기. ""는 캐릭터 원래 색.
    static let eyePresets = ["#111111", "#5B3A29", "#8B5A2B", "#2E7D32", "#1E88E5", "#26C6DA", "#7E57C2", "#E53935", "#F9A825", "#9E9E9E"]
    static let eyeOptions = [""] + eyePresets + SpecialEye.allCases.map(\.rawValue)

    private enum Keys {
        static let selected = "selectedCharacter"
        static let scale = "petScale"
        static let shuffleMode = "shuffleMode"
        static let eyeColors = "eyeColors"
        static let eyeShuffleMode = "eyeShuffleMode"
        static let shuffleExcludedCharacters = "shuffleExcludedCharacters"
        static let shuffleExcludedEyes = "shuffleExcludedEyes"
    }

    private let defaults: UserDefaults
    private let library: CharacterLibrary
    private var loader = CharacterLoader()
    private var loading: Task<Void, Never>?
    var root: URL { library.root }
    @Published private(set) var characters: [CharacterInfo] = []
    @Published private var loaded: LoadedCharacter?
    private var preview: Sprite?
    @Published var selectedID: String {
        didSet {
            if selectedID == oldValue, loaded != nil { return }
            defaults.set(selectedID, forKey: Keys.selected)
            loadSprites(showPreview: true)
        }
    }
    @Published var scale: Double {
        didSet {
            let clamped = scale.clamped(to: Self.scaleRange)
            guard clamped == scale else { scale = clamped; return }
            defaults.set(scale, forKey: Keys.scale)
        }
    }

    var scalePercent: String { "\(Int((scale * 100).rounded()))%" }

    /// 캐릭터 id → 사용자가 고른 눈 색. 없으면 캐릭터 원래 색.
    @Published private(set) var eyeColors: [String: String] {
        didSet { defaults.set(eyeColors, forKey: Keys.eyeColors) }
    }

    var eyeColor: String? {
        get { eyeColors[selectedID] }
        set {
            eyeColors[selectedID] = newValue
            if selected != nil { loadSprites() }
        }
    }

    @Published var shuffleMode: ShuffleMode {
        didSet {
            defaults.set(shuffleMode.rawValue, forKey: Keys.shuffleMode)
            scheduleShuffle(character: true)
        }
    }
    @Published var eyeShuffleMode: EyeShuffleMode {
        didSet {
            defaults.set(eyeShuffleMode.rawValue, forKey: Keys.eyeShuffleMode)
            scheduleShuffle(eyes: true)
        }
    }
    /// 셔플에서 뺀 캐릭터·눈. 뺀 것을 저장하므로 새로 추가한 캐릭터는 자동으로 셔플에 들어간다.
    @Published var excludedCharacters: Set<String> {
        didSet { defaults.set(Array(excludedCharacters), forKey: Keys.shuffleExcludedCharacters) }
    }
    @Published var excludedEyes: Set<String> {
        didSet { defaults.set(Array(excludedEyes), forKey: Keys.shuffleExcludedEyes) }
    }
    var isBusy: () -> Bool = { false }
    private var nextShuffle: Date?
    private var nextEyeShuffle: Date?
    private var shuffleTimer: Timer?
    var nextAutomaticShuffle: Date? { shuffleTimer?.fireDate }

    init(library: CharacterLibrary = .current(), defaults: UserDefaults = .standard) {
        self.library = library
        self.defaults = defaults
        shuffleMode = ShuffleMode(rawValue: defaults.integer(forKey: Keys.shuffleMode)) ?? .off
        selectedID = defaults.string(forKey: Keys.selected) ?? Self.defaultID
        eyeColors = defaults.dictionary(forKey: Keys.eyeColors) as? [String: String] ?? [:]
        eyeShuffleMode = EyeShuffleMode(rawValue: defaults.integer(forKey: Keys.eyeShuffleMode)) ?? .off
        excludedCharacters = Set(defaults.stringArray(forKey: Keys.shuffleExcludedCharacters) ?? [])
        excludedEyes = Set(defaults.stringArray(forKey: Keys.shuffleExcludedEyes) ?? [])
        let savedScale = defaults.double(forKey: Keys.scale)
        scale = savedScale > 0 ? savedScale.clamped(to: Self.scaleRange) : Self.defaultScale
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        } catch {
            NSLog("캐릭터 폴더 생성 실패: %@", error.localizedDescription)
        }
        reload()
        scheduleShuffle(character: true, eyes: true)
    }

    deinit {
        loading?.cancel()
        shuffleTimer?.invalidate()
    }

    func shuffle() {
        pickCharacter()
        scheduleShuffle(character: true)
    }

    func shuffleEyes() {
        pickEyes()
        scheduleShuffle(eyes: true)
    }

    func exerciseCompleted() {
        if shuffleMode == .afterExercise { shuffle() }
    }

    private func pickCharacter() {
        let candidates = ([Self.defaultID] + characters.map(\.id)).filter { $0 != selectedID && !excludedCharacters.contains($0) }
        if let pick = candidates.randomElement() { selectedID = pick }
    }

    private func pickEyes() {
        let candidates = Self.eyeOptions.filter { $0 != (eyeColor ?? "") && !excludedEyes.contains($0) }
        if let pick = candidates.randomElement() { eyeColor = pick.isEmpty ? nil : pick }
    }

    private func scheduleShuffle(character: Bool = false, eyes: Bool = false) {
        let now = Date()
        func deadline(_ minutes: Int) -> Date? {
            minutes > 0 ? now.addingTimeInterval(TimeInterval(minutes * 60)) : nil
        }
        if character { nextShuffle = deadline(shuffleMode.rawValue) }
        if eyes { nextEyeShuffle = deadline(eyeShuffleMode.rawValue) }
        updateTimer()
    }

    private func shuffleIfDue() {
        shuffleTimer = nil
        guard !isBusy() else { updateTimer(); return }
        let now = Date()
        let character = nextShuffle.map { $0 <= now } ?? false
        let eyes = nextEyeShuffle.map { $0 <= now } ?? false
        if character { pickCharacter() }
        if eyes { pickEyes() }
        scheduleShuffle(character: character, eyes: eyes)
    }

    /// 가장 이른 셔플 시각에만 깨운다. 운동 중이면 5초 뒤에 다시 확인한다.
    private func updateTimer() {
        let next = [nextShuffle, nextEyeShuffle].compactMap { $0 }.min()
        let fire = next.map { $0 <= Date() && isBusy() ? Date().addingTimeInterval(5) : $0 }
        if let timer = shuffleTimer, timer.isValid, timer.fireDate == fire { return }
        shuffleTimer?.invalidate()
        shuffleTimer = nil
        guard let fire else { return }
        let timer = Timer(fire: fire, interval: 0, repeats: false) { [weak self] _ in
            self?.shuffleIfDue()
        }
        RunLoop.main.add(timer, forMode: .common)
        shuffleTimer = timer
    }

    var selected: CharacterInfo? {
        characters.first { $0.id == selectedID }
    }

    /// 상태별로 펫을 어떻게 그릴지. 눈 설정(eyes.json)이 있으면 평소·알람·운동 중에는 눈동자를 직접 그린다.
    func appearance(for pose: PetPose) -> PetAppearance {
        guard let loaded else {
            return PetAppearance(sprite: preview, eyeColor: eyeColor)
        }
        let assets = loaded.assets
        let eyeColor = loaded.tint
        guard let sprite = assets.sprites[pose] ?? assets.sprites[.idle] else {
            return PetAppearance(eyeColor: eyeColor)
        }
        let eyes = [.idle, .alert, .exercise].contains(pose) ? loaded.eyes : nil
        let blink = pose == .idle && eyes != nil ? (assets.blink ?? assets.sprites[.closed]) : nil
        return PetAppearance(motion: loaded.eyes?.config.motion ?? CharacterMotion(), sprite: sprite,
                             liveEyes: eyes, blink: blink, frame: assets.frame, eyeColor: eyeColor)
    }

    func reload() {
        loader = CharacterLoader()
        characters = library.characters()
        var selection = selectedID
        let ids = Set(characters.map(\.id))
        for (old, new) in [("슬라임", "slime"), ("파란달팽이", "blue-snail")]
            where !ids.contains(old) && ids.contains(new) {
            if let color = eyeColors[old] {
                eyeColors[old] = nil
                if eyeColors[new] == nil { eyeColors[new] = color }
            }
            if excludedCharacters.contains(old) {
                excludedCharacters.remove(old)
                excludedCharacters.insert(new)
            }
            if selection == old { selection = new }
        }
        if !ids.contains(selection) { selection = Self.defaultID }
        if selection != selectedID {
            selectedID = selection
        } else {
            loadSprites(showPreview: true)
        }
    }

    private func loadSprites(showPreview: Bool = false) {
        loading?.cancel()
        guard let character = selected else {
            preview = nil
            loaded = nil
            return
        }
        if showPreview {
            preview = character.thumbnail.previewURL
                .flatMap { Sprite.downsampled($0, maxPixels: 224) }
                .map(Sprite.init(frame:))
            if preview != nil { loaded = nil }
        }
        let tint = eyeColor
        loading = Task { @MainActor [weak self, loader] in
            let result = await loader.load(character, tint: tint)
            guard !Task.isCancelled else { return }
            self?.preview = nil
            self?.loaded = result
        }
    }

    func waitForAssets() async {
        await loading?.value
    }
}
