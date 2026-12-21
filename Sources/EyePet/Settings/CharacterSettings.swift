import SwiftUI

struct CharacterSettings: View {
    @ObservedObject var characters: CharacterStore

    var body: some View {
        Form {
            Section("캐릭터") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 78), spacing: 10)], spacing: 10) {
                    CharacterTile(name: "기본", isSelected: characters.selectedID == CharacterStore.defaultID) {
                        characters.selectedID = CharacterStore.defaultID
                    } preview: {
                        PetCharacter(mode: .idle, exercise: nil, scale: 0.5)
                    }
                    ForEach(characters.characters) { character in
                        CharacterTile(name: character.id, isSelected: characters.selectedID == character.id) {
                            characters.selectedID = character.id
                        } preview: {
                            if let thumbnail = character.thumbnail {
                                Image(nsImage: thumbnail)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            }
                        }
                    }
                }
                .padding(.vertical, 4)

                HStack {
                    Text("크기")
                    // 로그 스케일: 25%(1/4)~400%(4배)에서 100%가 가운데에 오도록
                    Slider(value: logScale, in: log2(CharacterStore.scaleRange.lowerBound)...log2(CharacterStore.scaleRange.upperBound))
                    Text("\(Int((characters.scale * 100).rounded()))%")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    Button("기본값") { characters.scale = CharacterStore.defaultScale }
                        .disabled(characters.scale == CharacterStore.defaultScale)
                }
            }

            Section("눈 색깔 · \(characters.selected?.id ?? "기본")") {
                EyeColorPicker(characters: characters)
            }

            Section("셔플") {
                HStack {
                    Picker("캐릭터 바꾸기", selection: $characters.shuffleMode) {
                        ForEach(ShuffleMode.allCases) { Text($0.title).tag($0) }
                    }
                    Button("지금 셔플") { characters.shuffle() }
                }
                HStack {
                    Picker("눈 바꾸기", selection: $characters.eyeShuffleMode) {
                        ForEach(EyeShuffleMode.allCases) { Text($0.title).tag($0) }
                    }
                    Button("지금 셔플") { characters.shuffleEyes() }
                }
                ShufflePool(characters: characters)
                Text("고른 캐릭터·눈 중에서 지금과 다른 것으로 무작위로 바뀌어요. 알람·운동 중에는 끝날 때까지 기다려요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("미리보기 · \(characters.selected?.id ?? "기본")") {
                CharacterPreview(characters: characters)
            }

            Section {
                HStack {
                    Text(characters.root.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .textSelection(.enabled)
                    Spacer()
                    Button("새로고침") { characters.reload() }
                }
                Text("이 폴더에 캐릭터마다 폴더를 만들고 idle(필수), alert, exercise, closed, done 이미지를 넣은 뒤 새로고침하세요. PNG·GIF를 지원해요.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private var logScale: Binding<Double> {
        Binding(
            get: { log2(characters.scale) },
            set: { characters.scale = (pow(2, $0) * 100).rounded() / 100 }  // 1% 단위
        )
    }
}

/// 캐릭터마다 눈 색을 따로 기억한다. '원래 색'이면 캐릭터 그림의 색 그대로.
private struct EyeColorPicker: View {
    @ObservedObject var characters: CharacterStore

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 26), spacing: 6)], spacing: 6) {
            ForEach(CharacterStore.eyeOptions, id: \.self) { option in
                Button { characters.eyeColor = option.isEmpty ? nil : option } label: {
                    EyeSwatch(option: option, isSelected: (characters.eyeColor ?? "") == option)
                }
                .buttonStyle(.plain)
                .help(EyeSwatch.title(option))
            }
        }
        HStack {
            Text("직접 고르기")
            Spacer()
            ColorPicker("", selection: custom, supportsOpacity: false)
                .labelsHidden()
        }
        Text("지금: \(EyeSwatch.title(characters.eyeColor ?? "")) · 고른 눈은 캐릭터마다 따로 저장돼요.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private var custom: Binding<Color> {
        Binding(
            get: { characters.eyeColor.flatMap { SpecialEye(rawValue: $0) == nil ? Color(hex: $0) : nil } ?? .black },
            set: { characters.eyeColor = $0.hex }
        )
    }
}

/// 눈 보기 한 칸: ""(원래 색), "#RRGGBB", 특이한 눈
private struct EyeSwatch: View {
    let option: String
    var isSelected = false
    var dimmed = false

    static func title(_ option: String) -> String {
        if option.isEmpty { return "원래 색" }
        return SpecialEye(rawValue: option)?.title ?? option
    }

    var body: some View {
        ZStack {
            Circle().fill(Color.white)
            if option.isEmpty {
                Circle().fill(Color.primary.opacity(0.06))
                Text("원래").font(.system(size: 8)).foregroundStyle(.black)
            } else if let special = SpecialEye(rawValue: option) {
                SpecialPupil(style: special, radius: 9)
            } else {
                Circle().fill(Color(hex: option))
            }
        }
        .frame(width: 24, height: 24)
        .clipShape(Circle())
        .overlay(Circle().stroke(isSelected ? Palette.body : Color.primary.opacity(0.15), lineWidth: isSelected ? 2 : 1))
        .opacity(dimmed ? 0.25 : 1)
        .contentShape(Circle())
    }
}

/// 셔플할 캐릭터·눈 고르기. 빼둔 것을 저장한다.
private struct ShufflePool: View {
    @ObservedObject var characters: CharacterStore

    private var characterIDs: [String] { [CharacterStore.defaultID] + characters.characters.map(\.id) }

    var body: some View {
        DisclosureGroup("셔플할 캐릭터 (\(characterIDs.filter { !characters.excludedCharacters.contains($0) }.count)/\(characterIDs.count))") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), alignment: .leading)], alignment: .leading, spacing: 4) {
                ForEach(characterIDs, id: \.self) { id in
                    Toggle(id.isEmpty ? "기본" : id, isOn: included(id, in: \.excludedCharacters))
                        .toggleStyle(.checkbox)
                        .lineLimit(1)
                }
            }
            allNone(\.excludedCharacters, all: characterIDs)
        }
        DisclosureGroup("셔플할 눈 (\(CharacterStore.eyeOptions.filter { !characters.excludedEyes.contains($0) }.count)/\(CharacterStore.eyeOptions.count))") {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 26), spacing: 6)], spacing: 6) {
                ForEach(CharacterStore.eyeOptions, id: \.self) { option in
                    let on = included(option, in: \.excludedEyes)
                    Button { on.wrappedValue.toggle() } label: {
                        EyeSwatch(option: option, isSelected: on.wrappedValue, dimmed: !on.wrappedValue)
                    }
                    .buttonStyle(.plain)
                    .help(EyeSwatch.title(option))
                }
            }
            allNone(\.excludedEyes, all: CharacterStore.eyeOptions)
            Text("흐린 칸은 셔플에서 빠져요. 눌러서 넣고 뺄 수 있어요.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func included(_ id: String, in keyPath: ReferenceWritableKeyPath<CharacterStore, Set<String>>) -> Binding<Bool> {
        Binding(
            get: { !characters[keyPath: keyPath].contains(id) },
            set: { on in
                if on { characters[keyPath: keyPath].remove(id) } else { characters[keyPath: keyPath].insert(id) }
            }
        )
    }

    private func allNone(_ keyPath: ReferenceWritableKeyPath<CharacterStore, Set<String>>, all: [String]) -> some View {
        HStack {
            Button("모두 넣기") { characters[keyPath: keyPath] = [] }
            Button("모두 빼기") { characters[keyPath: keyPath] = Set(all) }
            Spacer()
        }
        .controlSize(.small)
    }
}
