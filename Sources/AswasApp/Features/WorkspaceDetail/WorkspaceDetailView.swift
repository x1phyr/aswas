import AswasCore
import SwiftUI

struct WorkspaceDetailView: View {
    let workspace: WorkspaceSnapshot
    let appState: AppState
    let managePermissions: (@MainActor () -> Void)?

    var body: some View {
        #if compiler(>=6.2)
        if #available(macOS 26, *) {
            preview.safeAreaBar(edge: .bottom) {
                restoreBar {
                    GlassEffectContainer(spacing: 10) {
                        HStack(spacing: 10) {
                            replaceButton.buttonStyle(.glass)
                            openButton.buttonStyle(.glassProminent)
                        }
                        .controlSize(.large)
                    }
                }
            }
            .scrollEdgeEffectStyle(.hard, for: .bottom)
        } else {
            legacyPreview
        }
        #else
        legacyPreview
        #endif
    }

    private var preview: some View {
        WorkspacePreviewView(workspace: workspace, appState: appState)
    }

    private var legacyPreview: some View {
        preview.safeAreaInset(edge: .bottom, spacing: 0) {
            restoreBar {
                HStack {
                    replaceButton.buttonStyle(.bordered)
                    openButton.buttonStyle(.borderedProminent)
                }
            }
            .background(.bar)
        }
    }

    private var restoreReady: Bool {
        workspace.finder.windows.contains { $0.tabs.count > 1 }
            ? appState.capabilities.canRestoreTabs
            : appState.capabilities.canRestoreWindows
    }

    private func restoreBar<Buttons: View>(@ViewBuilder buttons: () -> Buttons) -> some View {
        HStack(spacing: 12) {
            if appState.isOperating {
                ProgressView()
                    .controlSize(.small)
                    .accessibilityLabel(L10n.text("notice.operation_message"))
            } else if !restoreReady, let managePermissions {
                Button(action: managePermissions) {
                    ViewThatFits(in: .horizontal) {
                        Label(L10n.text("workspace.check_permissions"), systemImage: "lock.shield")
                        Image(systemName: "lock.shield")
                    }
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(L10n.text("workspace.check_permissions"))
                .help(L10n.text("workspace.restore_needs_permission"))
            }
            Spacer(minLength: 0)
            buttons()
                .fixedSize()
                .disabled(appState.isOperating)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var replaceButton: some View {
        Button(L10n.text("workspace.detail_restore_replace")) {
            Task { await appState.requestRestore(workspace, mode: .replace) }
        }
        .help(L10n.text("workspace.detail_restore_replace_help"))
    }

    private var openButton: some View {
        Button(L10n.text("workspace.detail_restore_open")) {
            Task { await appState.requestRestore(workspace, mode: .open) }
        }
        .help(L10n.text("workspace.detail_restore_open_help"))
        .keyboardShortcut(.defaultAction)
    }
}
