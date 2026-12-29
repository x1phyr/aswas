import AppKit
import AswasCore
import ServiceManagement
import SwiftUI

enum SettingsTab: Hashable {
    case general, permissions, advanced
}

struct SettingsView: View {
    @Bindable var appState: AppState
    @AppStorage("defaultRestoreMode") private var defaultRestoreMode = RestoreMode.open.rawValue
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage(AswasLocalization.languageDefaultsKey)
    private var appLanguage = AswasLanguage.system.rawValue

    var body: some View {
        TabView(selection: $appState.settingsTab) {
            general
                .tabItem { Label(L10n.text("settings.general"), systemImage: "gearshape") }
                .tag(SettingsTab.general)
            permissions
                .tabItem { Label(L10n.text("settings.permissions"), systemImage: "lock.shield") }
                .tag(SettingsTab.permissions)
            advanced
                .tabItem { Label(L10n.text("settings.advanced"), systemImage: "wrench.and.screwdriver") }
                .tag(SettingsTab.advanced)
        }
        .formStyle(.grouped)
    }

    private var general: some View {
        Form {
            Section {
                Picker(L10n.text("settings.language"), selection: $appLanguage) {
                    Text(L10n.text("language.system")).tag(AswasLanguage.system.rawValue)
                    Text(L10n.text("language.english")).tag(AswasLanguage.english.rawValue)
                    Text(L10n.text("language.simplified_chinese"))
                        .tag(AswasLanguage.simplifiedChinese.rawValue)
                }
                Toggle(L10n.text("settings.launch_login"), isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        appState.setLaunchAtLogin(enabled)
                    }
            }

            Section {
                Picker(L10n.text("settings.default_restore"), selection: $defaultRestoreMode) {
                    Text(L10n.text("settings.restore_open")).tag(RestoreMode.open.rawValue)
                    Text(L10n.text("settings.restore_replace")).tag(RestoreMode.replace.rawValue)
                }
            } footer: {
                Text(L10n.text("settings.confirm_required"))
            }
        }
    }

    private var permissions: some View {
        let scoped = FinderAccessFlow.current == .finderControl
        let needsAccess = appState.capabilities.accessibilityPermission == .required
        return Form {
            Section {
                permissionRow(
                    title: L10n.text("settings.finder_automation"),
                    status: automationStatus,
                    granted: appState.capabilities.automationPermission == .granted,
                    action: L10n.text("settings.request_permission")
                ) {
                    Task { await appState.requestAutomationPermission() }
                }
                permissionRow(
                    title: L10n.text(scoped ? "settings.finder_control" : "settings.accessibility"),
                    status: accessibilityStatus,
                    granted: !needsAccess,
                    action: L10n.text(scoped ? "settings.open_accessibility_settings" : "settings.request_accessibility")
                ) {
                    if scoped {
                        appState.openAccessibilitySettings()
                    } else {
                        Task { await appState.requestTabAccess() }
                    }
                }
            } header: {
                if let operation = appState.interruptedTabOperation {
                    Text(L10n.text(operation == .save ? "settings.retry_save" : "settings.retry_restore"))
                }
            } footer: {
                if appState.accessibilitySettingsOpenFailed {
                    Text(L10n.text("settings.accessibility_settings_unavailable"))
                        .foregroundStyle(.red)
                } else if !scoped {
                    Text(L10n.text(needsAccess ? "settings.accessibility_instructions" : "settings.accessibility_explanation"))
                } else if !needsAccess {
                    Text(L10n.text("settings.finder_control_granted"))
                }
            }

            if scoped && needsAccess {
                FinderControlGuide(appState: appState)
            } else {
                HStack {
                    Button(L10n.text("settings.check_again")) {
                        Task { await appState.recheckPermissions() }
                    }
                    Spacer()
                    if needsAccess {
                        Button(L10n.text("settings.open_accessibility_settings")) {
                            appState.openAccessibilitySettings()
                        }
                    }
                }
                .disabled(appState.isOperating)
            }
        }
        .task { await appState.recheckPermissions() }
        .onDisappear { appState.interruptedTabOperation = nil }
    }

    private func permissionRow(
        title: String,
        status: String,
        granted: Bool,
        action: String,
        request: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: granted ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .foregroundStyle(granted ? Color.green : .orange)
                .font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(status)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if !granted {
                Button(action, action: request)
                    .disabled(appState.isOperating)
            }
        }
        .padding(.vertical, 3)
    }

    private var advanced: some View {
        Form {
            Section {
                Button {
                    appState.openWorkspaceDataFolder()
                } label: {
                    Label(L10n.text("settings.open_data"), systemImage: "folder")
                }
            } footer: {
                Text(appState.workspaceDataDirectory.path)
                    .font(.caption.monospaced())
                    .textSelection(.enabled)
            }
        }
    }

    private var automationStatus: String {
        switch appState.capabilities.automationPermission {
        case .granted: L10n.text("status.granted")
        case .notDetermined: L10n.text("status.not_requested")
        case .denied: L10n.text("status.denied")
        case .finderUnavailable: L10n.text("status.finder_unavailable")
        case .unknown: L10n.text("status.unknown")
        }
    }

    private var accessibilityStatus: String {
        switch appState.capabilities.accessibilityPermission {
        case .notRequired: L10n.text("status.not_required")
        case .required: L10n.text("status.required")
        case .granted: L10n.text("status.granted")
        }
    }
}
