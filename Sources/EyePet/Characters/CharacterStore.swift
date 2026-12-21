import AppKit

/// 캐릭터 폴더(기본: 프로젝트의 EyePet/Characters)를 관리한다.
final class CharacterStore: ObservableObject {
    static let defaultID = ""
    static let scaleRange = 0.25...4.0
    static let defaultScale = 1.0
    /// 눈 색 고르기·셔플에 쓰는 보기. ""는 캐릭터 원래 색.
    static let eyePresets = ["#111111", "#5B3A29", "#8B5A2B", "#2E7D32", "#1E88E5", "#26C6DA", "#7E57C2", "#E53935", "#F9A825", "#9E9E9E"]
    static let eyeOptions = [""] + eyePresets + SpecialEye.allCases.map(\.rawValue)
    static let imageExtensions: Set<String> = ["png", "gif", "jpg", "jpeg", "heic", "webp"]

    private enum Keys {
        static let selected = "selectedCharacter"
        static let scale = "petScale"
        static let shuffleMode = "shuffleMode"
        static let eyeColors = "eyeColors"
        static let eyeShuffleMode = "eyeShuffleMode"
        static let shuffleExcludedCharacters = "shuffleExcludedCharacters"
        static let shuffleExcludedEyes = "shuffleExcludedEyes"
    }

    let root: URL
    @Published private(set) var characters: [CharacterInfo] = []
    @Published private(set) var sprites: [PetPose: Sprite] = [:]
    @Published private(set) var liveEyes: LiveEyes?
    @Published private(set) var frameLayers: FrameLayers?
    @Published var selectedID: String {
        didSet {
            UserDefaults.standard.set(selectedID, forKey: Keys.selected)
            loadSprites()
        }
    }
    @Published var scale: Double {
        didSet {
            let clamped = min(max(scale, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
            guard clamped == scale else { scale = clamped; return }
            UserDefaults.standard.set(scale, forKey: Keys.scale)
        }
    }

    /// 캐릭터 id → 사용자가 고른 눈 색. 없으면 캐릭터 원래 색.
    @Published private(set) var eyeColors: [String: String] {
        didSet { UserDefaults.standard.set(eyeColors, forKey: Keys.eyeColors) }
    }
    private var plainEyes: LiveEyes?

    /// 지금 캐릭터의 눈 색. nil로 두면 원래 색으로 돌아간다.
    var eyeColor: String? {
        get { eyeColors[selectedID] }
        set {
            eyeColors[selectedID] = newValue
            liveEyes = plainEyes?.tinted(newValue)
        }
    }

    @Published var shuffleMode: ShuffleMode {
        didSet {
            UserDefaults.standard.set(shuffleMode.rawValue, forKey: Keys.shuffleMode)
            scheduleShuffle()
        }
    }
    @Published var eyeShuffleMode: EyeShuffleMode {
        didSet {
            UserDefaults.standard.set(eyeShuffleMode.rawValue, forKey: Keys.eyeShuffleMode)
            scheduleEyeShuffle()
        }
    }
    /// 셔플에서 뺀 캐릭터·눈. 뺀 것을 저장하므로 새로 추가한 캐릭터는 자동으로 셔플에 들어간다.
    @Published var excludedCharacters: Set<String> {
        didSet { UserDefaults.standard.set(Array(excludedCharacters), forKey: Keys.shuffleExcludedCharacters) }
    }
    @Published var excludedEyes: Set<String> {
        didSet { UserDefaults.standard.set(Array(excludedEyes), forKey: Keys.shuffleExcludedEyes) }
    }
    /// 알람·운동 중에는 캐릭터를 바꾸지 않도록 (AppDelegate가 설정)
    var isBusy: () -> Bool = { false }
    private var nextShuffle: Date?
    private var nextEyeShuffle: Date?
    private var shuffleTimer: Timer?

    init() {
        root = Self.resolveRoot()
        let defaults = UserDefaults.standard
        shuffleMode = ShuffleMode(rawValue: defaults.integer(forKey: Keys.shuffleMode)) ?? .off
        selectedID = defaults.string(forKey: Keys.selected) ?? Self.defaultID
        eyeColors = defaults.dictionary(forKey: Keys.eyeColors) as? [String: String] ?? [:]
        eyeShuffleMode = EyeShuffleMode(rawValue: defaults.integer(forKey: Keys.eyeShuffleMode)) ?? .off
        excludedCharacters = Set(defaults.stringArray(forKey: Keys.shuffleExcludedCharacters) ?? [])
        excludedEyes = Set(defaults.stringArray(forKey: Keys.shuffleExcludedEyes) ?? [])
        let savedScale = defaults.double(forKey: Keys.scale)
        scale = savedScale > 0 ? savedScale : Self.defaultScale
        prepareFolder()
        reload()
        scheduleShuffle()
        scheduleEyeShuffle()
        let timer = Timer(timeInterval: 5, repeats: true) { [weak self] _ in self?.shuffleIfDue() }
        RunLoop.main.add(timer, forMode: .common)
        shuffleTimer = timer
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
    }

    /// 셔플에 넣은 눈 중 지금과 다른 것을 무작위로 골라 지금 캐릭터에 입힌다.
    func shuffleEyes() {
        let candidates = Self.eyeOptions.filter { $0 != (eyeColor ?? "") && !excludedEyes.contains($0) }
        if let pick = candidates.randomElement() { eyeColor = pick.isEmpty ? nil : pick }
        scheduleEyeShuffle()
    }

    private func scheduleEyeShuffle() {
        nextEyeShuffle = eyeShuffleMode == .off ? nil : Date().addingTimeInterval(TimeInterval(eyeShuffleMode.rawValue * 60))
    }

    /// 시간이 됐어도 알람·운동 중이면 다음 확인 때까지 미룬다.
    private func shuffleIfDue() {
        guard !isBusy() else { return }
        if let nextShuffle, Date() >= nextShuffle { shuffle() }
        if let nextEyeShuffle, Date() >= nextEyeShuffle { shuffleEyes() }
    }

    /// 1) build.sh가 Info.plist에 적어 둔 프로젝트의 Characters 폴더
    /// 2) 프로젝트 폴더를 옮긴 경우, 빌드 때 앱 번들에 복사해 둔 Characters
    /// 3) 그 외(swift run 등)에는 Application Support
    private static func resolveRoot() -> URL {
        let fm = FileManager.default
        if let path = Bundle.main.object(forInfoDictionaryKey: "EyePetCharactersDir") as? String,
           fm.fileExists(atPath: path) {
            return URL(fileURLWithPath: path, isDirectory: true)
        }
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent("Characters", isDirectory: true),
           fm.fileExists(atPath: bundled.path) {
            return bundled
        }
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appendingPathComponent("EyePet/Characters", isDirectory: true)
    }

    var selected: CharacterInfo? {
        characters.first { $0.id == selectedID }
    }

    /// 해당 상태 이미지가 없으면 idle 이미지를 쓴다. 기본 캐릭터면 nil.
    func sprite(for pose: PetPose) -> Sprite? {
        sprites[pose] ?? sprites[.idle]
    }

    /// 상태별로 펫을 어떻게 그릴지. 눈 설정(eyes.json)이 있으면 평소·알람·운동 중에는 눈동자를 직접 그린다.
    func appearance(for pose: PetPose) -> PetAppearance {
        guard let sprite = sprite(for: pose) else { return PetAppearance(eyeColor: eyeColor) }
        if let liveEyes, [.idle, .alert, .exercise].contains(pose) {
            return PetAppearance(sprite: sprite, liveEyes: liveEyes, blink: pose == .idle ? sprites[.closed] : nil,
                                 frame: frameLayers, eyeColor: eyeColor)
        }
        return PetAppearance(sprite: sprite, frame: frameLayers, eyeColor: eyeColor)
    }

    func reload() {
        characters = scanCharacters()
        if selected == nil && selectedID != Self.defaultID {
            selectedID = Self.defaultID
        } else {
            loadSprites()
        }
    }

    private func loadSprites() {
        guard let character = selected else {
            sprites = [:]
            plainEyes = nil
            liveEyes = nil
            frameLayers = nil
            return
        }
        let idle = character.files[.idle].flatMap { Sprite(url: $0) }
        let face = idle?.frames.first
        plainEyes = LiveEyes(folder: character.folder, idle: face)
        liveEyes = plainEyes?.tinted(eyeColor)
        frameLayers = FrameLayers(folder: character.folder)
        var loaded: [PetPose: Sprite] = [:]
        loaded[.idle] = idle
        for (pose, url) in character.files where pose != .idle {
            loaded[pose] = Sprite(url: url, over: face)
        }
        sprites = loaded
    }

    private func scanCharacters() -> [CharacterInfo] {
        let fm = FileManager.default
        guard let folders = try? fm.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles
        ) else { return [] }

        return folders
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .compactMap { folder -> CharacterInfo? in
                let files = (try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
                var poses: [PetPose: URL] = [:]
                for file in files.sorted(by: { $0.path < $1.path }) where Self.imageExtensions.contains(file.pathExtension.lowercased()) {
                    let overlay = Sprite.isOverlay(file)
                    let stem = overlay ? file.deletingPathExtension().deletingPathExtension() : file.deletingPathExtension()
                    guard let pose = PetPose(rawValue: stem.lastPathComponent.lowercased()) else { continue }
                    // 전체 이미지가 있으면 우선한다. idle은 반드시 독립된 이미지여야 한다.
                    if overlay && (pose == .idle || poses[pose] != nil) { continue }
                    poses[pose] = file
                }
                guard let idle = poses[.idle] else { return nil }  // idle 이미지는 필수
                return CharacterInfo(id: folder.lastPathComponent, folder: folder, files: poses,
                                     thumbnail: Self.thumbnail(folder: folder, idle: idle))
            }
            .sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }

    /// 액자가 있으면 배경 + 캐릭터 + 틀을 합쳐서 썸네일로
    private static func thumbnail(folder: URL, idle: URL) -> NSImage? {
        guard let person = NSImage(contentsOf: idle) else { return nil }
        guard let back = NSImage(contentsOf: folder.appendingPathComponent("frame_back.png")),
              let front = NSImage(contentsOf: folder.appendingPathComponent("frame_front.png")) else { return person }
        return NSImage(size: back.size, flipped: false) { rect in
            back.draw(in: rect)
            person.draw(in: rect)
            front.draw(in: rect)
            return true
        }
    }

    private func prepareFolder() {
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let readme = root.appendingPathComponent("README.txt")
        guard !FileManager.default.fileExists(atPath: readme.path) else { return }
        let text = """
        EyePet 캐릭터 폴더

        캐릭터마다 폴더를 하나씩 만들고, 아래 이름으로 이미지를 넣으세요.
        폴더 이름이 캐릭터 이름으로 표시됩니다.

          idle      평소 모습 (필수)
          alert     알람이 울릴 때
          exercise  눈 운동 중
          closed    눈 감고 쉬는 단계
          done      운동을 마쳤을 때

        지원 형식: png, gif(애니메이션), jpg, heic, webp
        없는 이미지는 idle 이미지로 대신 표시됩니다. 배경이 투명한 PNG/GIF를 추천해요.

        예)
          Characters/my-pet/idle.png
          Characters/my-pet/alert.gif
          Characters/homer/idle.gif

        파일을 넣은 뒤 설정 창의 '새로고침'을 누르세요.
        """
        try? text.write(to: readme, atomically: true, encoding: .utf8)
    }
}
