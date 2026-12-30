import ServiceManagement
import SwiftUI

struct AlarmSettings: View {
    @ObservedObject var state: PetState

    var body: some View {
        Form {
            Section("알람 간격") {
                HStack(spacing: 6) {
                    ForEach(PetState.intervalPresets, id: \.self) { minutes in
                        Button(formatMinutes(minutes)) { state.intervalMinutes = minutes }
                            .buttonStyle(.bordered)
                            .tint(minutes == state.intervalMinutes ? Palette.body : nil)
                    }
                    Spacer()
                }
                HStack {
                    Text("직접 설정")
                    Spacer()
                    NumberField(value: hours, range: 0...(PetState.intervalRange.upperBound / 60), step: 1)
                    Text("시간")
                    NumberField(value: minutes, range: 0...59, step: 5)
                    Text("분")
                }
                Text("지금: \(formatMinutes(state.intervalMinutes))마다 알림. 최소 1분, 최대 \(formatMinutes(PetState.intervalRange.upperBound))까지 정할 수 있어요. 바꾸면 타이머가 새로 시작돼요. 맥북 덮개를 닫아 둔 동안은 타이머가 멈춰요.")
                    .captionStyle()
            }

            Section("미루기") {
                Stepper(value: $state.snoozeMinutes, in: PetState.snoozeRange) {
                    Text("'미루기'를 누르면 \(state.snoozeMinutes)분 뒤에 다시 알림")
                }
            }

            Section {
                LoginItemToggle()
            }

            Section {
                LabeledContent("다음 눈 운동까지") {
                    if state.mode == .idle {
                        AlarmCountdown(state: state)
                    } else {
                        Text("지금!")
                    }
                }
                LabeledContent("오늘 완료", value: "\(state.completedToday)회")
            }
        }
        .formStyle(.grouped)
        .onAppear { state.refreshCompletedToday() }
    }

    private var hours: Binding<Int> {
        Binding(
            get: { state.intervalMinutes / 60 },
            set: { state.intervalMinutes = $0 * 60 + state.intervalMinutes % 60 }
        )
    }

    private var minutes: Binding<Int> {
        Binding(
            get: { state.intervalMinutes % 60 },
            set: { state.intervalMinutes = state.intervalMinutes / 60 * 60 + $0 }
        )
    }
}

/// 로그인할 때 자동으로 실행. 상태는 시스템 설정(로그인 항목)에서도 바뀔 수 있어서 저장하지 않고 매번 읽는다.
private struct LoginItemToggle: View {
    @State private var enabled = SMAppService.mainApp.status == .enabled
    @State private var error: String?

    var body: some View {
        Toggle("로그인할 때 자동으로 실행", isOn: Binding(get: { enabled }, set: set))
        if let error {
            Text(error)
                .font(.caption)
                .foregroundStyle(.red)
        } else if SMAppService.mainApp.status == .requiresApproval {
            Text("시스템 설정 → 일반 → 로그인 항목에서 허용해 주세요.")
                .captionStyle()
        }
    }

    private func set(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            error = nil
        } catch {
            self.error = "바꾸지 못했어요: \(error.localizedDescription)"
        }
        enabled = SMAppService.mainApp.status == .enabled
    }
}
