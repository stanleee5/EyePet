import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private let state = PetState()
    private let characters = CharacterStore()
    private var petWindow: PetWindowController!
    private var panel: NSPanel { petWindow.panel }
    private var statusItem: NSStatusItem!
    private var settingsWindow: NSWindow?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupPanel()
        setupStatusItem()

        state.onAlert = { [weak self] in self?.panel.orderFrontRegardless() }
        state.onExerciseStarted = state.onAlert
        state.onCompleted = { [weak self] in
            if self?.state.mode == .idle { self?.characters.exerciseCompleted() }
        }
        characters.isBusy = { [weak self] in self?.state.mode != .idle }
        state.$mode
            .map { $0 == .alerting ? "👀❗️" : "👀" }
            .removeDuplicates()
            .sink { [weak self] in self?.statusItem.button?.title = $0 }
            .store(in: &cancellables)

        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.state.handleWake()
        }
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            self?.state.handleSleep()
        }

        // 개발용: 선택된 캐릭터의 장면들을 PNG로 저장하고 종료 (--render-frames <폴더>)
        if let i = CommandLine.arguments.firstIndex(of: "--render-frames"), i + 1 < CommandLine.arguments.count {
            let directory = URL(fileURLWithPath: CommandLine.arguments[i + 1])
            Task { @MainActor in
                await characters.waitForAssets()
                FrameExporter.render(characters: characters, to: directory)
                NSApp.terminate(nil)
            }
            return
        }

        // 개발용: 키보드 포커스를 가져가지 않고 설정 창만 띄운다.
        if CommandLine.arguments.contains("--settings") {
            makeSettingsWindowIfNeeded()
            settingsWindow?.orderFrontRegardless()
        }
    }

    // 메뉴 막대 아이콘이 가려져도 Finder나 Spotlight에서 다시 열 수 있다.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panel.orderFrontRegardless()
        return false
    }

    private func setupPanel() {
        petWindow = PetWindowController(characters: characters)
        petWindow.setContent(PetView(
            state: state,
            characters: characters,
            placement: petWindow.placement,
            onDrag: { [weak self] ended in
                if ended { self?.petWindow.dragEnded() } else { self?.petWindow.dragChanged() }
            },
            onOpenSettings: { [weak self] in self?.openSettings() },
            onHide: { [weak self] in self?.togglePet() },
            onQuit: { NSApp.terminate(nil) }
        ))
        panel.orderFrontRegardless()
    }


    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        state.refreshCompletedToday()
        menu.removeAllItems()

        menu.addItem(disabledItem(statusText()))
        menu.addItem(disabledItem("오늘 완료: \(state.completedToday)회"))
        menu.addItem(.separator())

        menu.addItem(item("지금 눈 운동하기", #selector(startNow)))
        menu.addItem(item("캐릭터 셔플", #selector(shuffleCharacter)))
        menu.addItem(item("눈 셔플", #selector(shuffleEyes)))

        menu.addItem(item("설정…", #selector(openSettings), key: ","))
        menu.addItem(item(panel.isVisible ? "펫 숨기기" : "펫 보이기", #selector(togglePet)))
        menu.addItem(.separator())
        menu.addItem(item("종료", #selector(quit), key: "q"))
    }

    private func statusText() -> String {
        switch state.mode {
        case .idle:
            return "다음 눈 운동까지 \(formatCountdown(state.secondsUntilAlarm))"
        case .alerting: return "눈 운동 할 시간이에요!"
        case .exercising: return "눈 운동 중…"
        case .awaitingConfirm: return "완료 확인을 기다리는 중"
        case .celebrating: return "완료! 👏"
        }
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    private func disabledItem(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    @objc private func startNow() {
        state.startExercise()
    }

    @objc private func shuffleCharacter() {
        characters.shuffle()
    }

    @objc private func shuffleEyes() {
        characters.shuffleEyes()
    }

    @objc private func openSettings() {
        makeSettingsWindowIfNeeded()
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func makeSettingsWindowIfNeeded() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(
                rootView: SettingsView(state: state, characters: characters)
            ))
            window.styleMask = [.titled, .closable]
            window.title = "EyePet 설정"
            window.delegate = self
            window.isReleasedWhenClosed = false
            window.setContentSize(window.contentViewController!.view.fittingSize)  // 크기를 먼저 정해야 가운데 정렬이 맞는다
            window.center()
            settingsWindow = window
        }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        // 숨은 탭에서 미리보기의 TimelineView가 계속 실행되지 않도록 뷰 트리도 해제한다.
        window.contentViewController = nil
        settingsWindow = nil
    }

    @objc private func togglePet() {
        if panel.isVisible { panel.orderOut(nil) } else { panel.orderFrontRegardless() }
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
