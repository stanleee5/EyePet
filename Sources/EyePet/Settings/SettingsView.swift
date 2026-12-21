import SwiftUI

struct SettingsView: View {
    @ObservedObject var state: PetState
    @ObservedObject var characters: CharacterStore
    @AppStorage("settingsTab") private var tab = "character"  // 마지막으로 본 탭을 기억

    var body: some View {
        TabView(selection: $tab) {
            CharacterSettings(characters: characters)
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
        .onAppear { characters.reload() }
    }
}
