import AppKit

/// 번들 리소스는 읽기 전용이다. 같은 이름의 사용자 캐릭터가 있으면 우선한다.
struct CharacterLibrary {
    let root: URL
    let bundled: URL?
    private static let imageExtensions: Set<String> = ["png", "gif", "jpg", "jpeg", "heic", "webp"]

    static func current(bundle: Bundle = .main) -> Self {
        let fm = FileManager.default
        let bundled = bundle.resourceURL?.appendingPathComponent("Characters", isDirectory: true)
        if bundle.object(forInfoDictionaryKey: "EyePetDevelopment") as? Bool == true {
            let project = bundle.bundleURL.deletingLastPathComponent().deletingLastPathComponent()
            let folder = project.appendingPathComponent("Characters", isDirectory: true)
            if fm.fileExists(atPath: project.appendingPathComponent("Package.swift").path),
               fm.fileExists(atPath: folder.path) {
                return Self(root: folder, bundled: nil)
            }
        }
        let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return Self(root: support.appendingPathComponent("EyePet/Characters", isDirectory: true),
                    bundled: bundled)
    }

    func characters() -> [CharacterInfo] {
        var entries: [String: CharacterInfo] = [:]
        for root in [bundled, root].compactMap({ $0 }) {
            for folder in directories(in: root) {
                let name = folder.lastPathComponent
                if let item = character(in: folder, group: entries[name]?.group) {
                    entries[item.id] = item
                } else {
                    for child in directories(in: folder) {
                        if let item = character(in: child, group: name) { entries[item.id] = item }
                    }
                }
            }
        }
        return entries.values.sorted { lhs, rhs in
            switch (lhs.group, rhs.group) {
            case let (a?, b?) where a != b:
                let order = a.localizedStandardCompare(b)
                return order == .orderedSame ? a < b : order == .orderedAscending
            case (_?, nil): return true
            case (nil, _?): return false
            default: return lhs.id.localizedStandardCompare(rhs.id) == .orderedAscending
            }
        }
    }

    private func directories(in root: URL) -> [URL] {
        let urls = try? FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles
        )
        return (urls ?? []).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private func character(in folder: URL, group: String?) -> CharacterInfo? {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var poses: [PetPose: URL] = [:]
        for file in files.sorted(by: { $0.path < $1.path }) where Self.imageExtensions.contains(file.pathExtension.lowercased()) {
            let overlay = Sprite.isOverlay(file)
            let stem = overlay ? file.deletingPathExtension().deletingPathExtension() : file.deletingPathExtension()
            guard let pose = PetPose(rawValue: stem.lastPathComponent.lowercased()) else { continue }
            // 전체 이미지가 있으면 우선한다. idle은 반드시 독립된 이미지여야 한다.
            if overlay && (pose == .idle || poses[pose] != nil) { continue }
            poses[pose] = file
        }
        guard let idle = poses[.idle], Sprite.isReadable(idle) else { return nil }
        let preview = files.first { $0.lastPathComponent == "preview.png" }
        let id = folder.lastPathComponent
        return CharacterInfo(id: id, group: group, folder: folder, files: poses,
                             thumbnail: CharacterThumbnail(folder: folder, idle: idle, previewURL: preview))
    }
}
