import Foundation

final class CharacterAssets {
    let eyes: LiveEyes?
    let blink: Sprite?
    let frame: FrameLayers?
    let sprites: [PetPose: Sprite]

    init(folder: URL, files: [PetPose: URL]) {
        let idle = files[.idle].flatMap { Sprite(url: $0) }
        let face = idle?.frames.first
        eyes = LiveEyes(folder: folder, idle: face)
        blink = eyes?.config.blink.flatMap { Sprite(url: folder.appendingPathComponent($0), over: face) }
        frame = FrameLayers(folder: folder)
        var loaded: [PetPose: Sprite] = [:]
        loaded[.idle] = idle
        for (pose, url) in files where pose != .idle {
            loaded[pose] = Sprite(url: url, over: face)
            if loaded[pose] == nil { NSLog("캐릭터 이미지 로드 실패: %@", url.path) }
        }
        sprites = loaded
    }
}

struct LoadedCharacter {
    let assets: CharacterAssets
    let tint: String?
    let eyes: LiveEyes?
}

/// 디코딩을 UI와 분리한다. 새로고침할 때는 캐시도 새로 만든다.
actor CharacterLoader {
    private let cache = NSCache<NSURL, CharacterAssets>()

    init() {
        cache.countLimit = 3
    }

    func load(_ character: CharacterInfo, tint: String?) -> LoadedCharacter? {
        guard !Task.isCancelled else { return nil }
        let folder = character.folder
        let assets: CharacterAssets
        if let cached = cache.object(forKey: folder as NSURL) {
            assets = cached
        } else {
            assets = CharacterAssets(folder: folder, files: character.files)
            guard assets.sprites[.idle] != nil else { return nil }
            cache.setObject(assets, forKey: folder as NSURL)
        }
        guard !Task.isCancelled else { return nil }
        return LoadedCharacter(assets: assets, tint: tint, eyes: assets.eyes?.tinted(tint))
    }
}
