import Foundation

/// 한 캐릭터의 이미지를 모두 준비한 다음 한 번에 교체한다.
final class CharacterAssets {
    let eyes: LiveEyes?
    let frame: FrameLayers?
    let sprites: [PetPose: Sprite]

    init(folder: URL, files: [PetPose: URL]) {
        let idle = files[.idle].flatMap { Sprite(url: $0) }
        let face = idle?.frames.first
        eyes = LiveEyes(folder: folder, idle: face)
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

    func load(folder: URL, files: [PetPose: URL], tint: String?) -> LoadedCharacter? {
        guard !Task.isCancelled else { return nil }
        let assets: CharacterAssets
        if let cached = cache.object(forKey: folder as NSURL) {
            assets = cached
        } else {
            assets = CharacterAssets(folder: folder, files: files)
            cache.setObject(assets, forKey: folder as NSURL)
        }
        guard !Task.isCancelled else { return nil }
        return LoadedCharacter(assets: assets, tint: tint, eyes: assets.eyes?.tinted(tint))
    }
}
