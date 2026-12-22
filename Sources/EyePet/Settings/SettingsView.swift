import SwiftUI

struct SettingsView: View {
    let state: PetState
    let characters: CharacterStore
    @AppStorage("settingsTab") private var tab = "character"

    var body: some View {
        TabView(selection: $tab) {
            CharacterSettings(characters: characters, showPreview: tab == "character")
                .tabItem { Label("캐릭터", systemImage: "face.smiling") }
                .tag("character")
            AlarmSettings(state: state)
                .tabItem { Label("알람", systemImage: "bell") }
                .tag("alarm")
            RoutineSettings(state: state)
                .tabItem { Label("눈 운동", systemImage: "eye") }
                .tag("routine")
        }
        .frame(width: 480, height: 760)
    }
}

extension View {
    func captionStyle() -> some View {
        font(.caption).foregroundStyle(.secondary)
    }
}
