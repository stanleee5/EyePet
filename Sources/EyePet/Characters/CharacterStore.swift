import AppKit

/// 캐릭터 선택, 표시 설정과 자동 셔플을 관리한다.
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
    @Published var selectedID: String {
        didSet {
            guard selectedID != oldValue else { return }
            defaults.set(selectedID, forKey: Keys.selected)
            loadSprites()
        }
    }
    @Published var scale: Double {
        didSet {
            let clamped = min(max(scale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
            guard clamped == scale else { scale = clamped; return }
            defaults.set(scale, forKey: Keys.scale)
        }
    }

    /// 캐릭터 id → 사용자가 고른 눈 색. 없으면 캐릭터 원래 색.
    @Published private(set) var eyeColors: [String: String] {
        didSet { defaults.set(eyeColors, forKey: Keys.eyeColors) }
    }

    /// 지금 캐릭터의 눈 색. nil로 두면 원래 색으로 돌아간다.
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
            scheduleShuffle()
        }
    }
    @Published var eyeShuffleMode: EyeShuffleMode {
        didSet {
            defaults.set(eyeShuffleMode.rawValue, forKey: Keys.eyeShuffleMode)
            scheduleEyeShuffle()
        }
    }
    /// 셔플에서 뺀 캐릭터·눈. 뺀 것을 저장하므로 새로 추가한 캐릭터는 자동으로 셔플에 들어간다.
    @Published var excludedCharacters: Set<String> {
        didSet { defaults.set(Array(excludedCharacters), forKey: Keys.shuffleExcludedCharacters) }
    }
    @Published var excludedEyes: Set<String> {
        didSet { defaults.set(Array(excludedEyes), forKey: Keys.shuffleExcludedEyes) }
    }
    /// 알람·운동 중에는 캐릭터를 바꾸지 않도록 (AppDelegate가 설정)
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
        scale = savedScale > 0 ? min(max(savedScale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound) : Self.defaultScale
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        } catch {
            NSLog("캐릭터 폴더 생성 실패: %@", error.localizedDescription)
        }
        reload()
        scheduleShuffle()
        scheduleEyeShuffle()
    }

    deinit {
        loading?.cancel()
        shuffleTimer?.invalidate()
    }

    // MARK: - 셔플

    /// 셔플에 넣은 캐릭터(기본 포함) 중 지금과 다른 것을 무작위로 고른다.
    func shuffle() {
        let candidates = ([Self.defaultID] + characters.map(\.id)).filter { $0 != selectedID && !excludedCharacters.contains($0) }
        if let pick = candidates.randomElement() { selectedID = pick }
        scheduleShuffle()
    }

    func exerciseCompleted() {
        if shuffleMode == .afterExercise { shuffle() }
    }

    private func scheduleShuffle() {
        nextShuffle = shuffleMode.rawValue > 0 ? Date().addingTimeInterval(TimeInterval(shuffleMode.rawValue * 60)) : nil
        updateTimer()
    }

    /// 셔플에 넣은 눈 중 지금과 다른 것을 무작위로 골라 지금 캐릭터에 입힌다.
    func shuffleEyes() {
        let candidates = Self.eyeOptions.filter { $0 != (eyeColor ?? "") && !excludedEyes.contains($0) }
        if let pick = candidates.randomElement() { eyeColor = pick.isEmpty ? nil : pick }
        scheduleEyeShuffle()
    }

    private func scheduleEyeShuffle() {
        nextEyeShuffle = eyeShuffleMode == .off ? nil : Date().addingTimeInterval(TimeInterval(eyeShuffleMode.rawValue * 60))
        updateTimer()
    }

    /// 시간이 됐어도 알람·운동 중이면 다음 확인 때까지 미룬다.
    private func shuffleIfDue() {
        defer { updateTimer() }
        guard !isBusy() else { return }
        if let nextShuffle, Date() >= nextShuffle { shuffle() }
        if let nextEyeShuffle, Date() >= nextEyeShuffle { shuffleEyes() }
    }

    /// 가장 이른 셔플 시각에만 깨운다. 운동 중이면 5초 뒤에 다시 확인한다.
    private func updateTimer() {
        shuffleTimer?.invalidate()
        shuffleTimer = nil
        guard let next = [nextShuffle, nextEyeShuffle].compactMap({ $0 }).min() else { return }
        let fire = next <= Date() && isBusy() ? Date().addingTimeInterval(5) : next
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
        guard let loaded else { return PetAppearance(eyeColor: eyeColor) }
        let assets = loaded.assets
        let eyeColor = loaded.tint
        guard let sprite = assets.sprites[pose] ?? assets.sprites[.idle] else {
            return PetAppearance(eyeColor: eyeColor)
        }
        if let liveEyes = loaded.eyes, [.idle, .alert, .exercise].contains(pose) {
            return PetAppearance(sprite: sprite, liveEyes: liveEyes, blink: pose == .idle ? assets.sprites[.closed] : nil,
                                 frame: assets.frame, eyeColor: eyeColor)
        }
        return PetAppearance(sprite: sprite, frame: assets.frame, eyeColor: eyeColor)
    }

    func reload() {
        loader = CharacterLoader()
        characters = library.characters()
        if selected == nil && selectedID != Self.defaultID {
            selectedID = Self.defaultID
        } else {
            loadSprites()
        }
    }

    private func loadSprites() {
        loading?.cancel()
        guard let character = selected else {
            loaded = nil
            return
        }
        let tint = eyeColor
        let folder = character.folder
        let files = character.files
        loading = Task { @MainActor [weak self, loader] in
            guard let result = await loader.load(folder: folder, files: files, tint: tint),
                  !Task.isCancelled else { return }
            self?.loaded = result
        }
    }

    func waitForAssets() async {
        await loading?.value
    }
}
