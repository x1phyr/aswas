import AswasCore
import SwiftUI

@main
struct AswasApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @AppStorage(AswasLocalization.languageDefaultsKey)
    private var appLanguage = AswasLanguage.system.rawValue

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(appState: appState)
                .id(appLanguage)
        } label: {
            MenuBarStatusLabel()
                .onReceive(NotificationCenter.default.publisher(
                    for: NSApplication.didBecomeActiveNotification
                )) { _ in
                    Task { await appState.recheckPermissions() }
                }
        }
        .menuBarExtraStyle(.menu)

        Window("aswas", id: AppDelegate.mainWindowID) {
            WorkspaceListView(appState: appState)
                .environment(\.locale, AswasLocalization.language.locale)
                .id(appLanguage)
                .frame(minWidth: 860, minHeight: 560)
                .task { await appState.refresh() }
        }
        .defaultSize(width: 1120, height: 720)
        .windowToolbarStyle(.unified)
        .commands { SidebarCommands() }

        Window(L10n.text("save.title"), id: "menu-save") {
            MenuBarSaveView(appState: appState)
                .id(appLanguage)
        }
        .windowResizability(.contentSize)

        Settings {
            SettingsView(appState: appState)
                .id(appLanguage)
                .frame(width: 540, height: settingsHeight)
        }
    }

    private var settingsHeight: CGFloat {
        guard appState.settingsTab == .permissions,
              FinderAccessFlow.current == .finderControl,
              appState.capabilities.accessibilityPermission == .required else { return 360 }
        return 476
    }
}

private struct MenuBarStatusLabel: View {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Label("aswas", systemImage: "folder.badge.gearshape")
            .task {
                guard AppDelegate.consumeInitialMainWindowRequest() else { return }
                AppDelegate.prepareToShowMainWindow()
                openWindow(id: AppDelegate.mainWindowID)
            }
            .onReceive(NotificationCenter.default.publisher(for: .aswasShowMainWindow)) { _ in
                AppDelegate.prepareToShowMainWindow()
                openWindow(id: AppDelegate.mainWindowID)
            }
            .onReceive(NotificationCenter.default.publisher(for: .aswasShowPermissions)) { _ in
                NSApp.activate(ignoringOtherApps: true)
                openSettings()
            }
    }
}
