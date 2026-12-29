import AppKit
import SwiftUI

struct FinderControlGuide: View {
    let appState: AppState
    @State private var copiedPath = false
    private enum Verification { case idle, checking, missing }
    @State private var verification = Verification.idle

    var body: some View {
        Section {
            step(1, title: "settings.finder_add", detail: "settings.finder_add_help") {
                Button(L10n.text(copiedPath ? "settings.path_copied" : "settings.copy_path")) {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    copiedPath = pasteboard.setString(Bundle.main.bundleURL.path, forType: .string)
                }
                .help(Bundle.main.bundleURL.path)
                .task(id: copiedPath) {
                    guard copiedPath else { return }
                    try? await Task.sleep(for: .seconds(2))
                    copiedPath = false
                }
            }
            step(2, title: "settings.finder_choose", detail: "settings.finder_choose_help") {
                EmptyView()
            }
            step(
                3,
                title: verification == .missing ? "settings.finder_verify_missing" : "settings.finder_verify",
                detail: verification == .missing ? "settings.finder_verify_help_missing" : "settings.finder_verify_help"
            ) {
                Button(L10n.text(verification == .checking ? "settings.verifying" : "settings.verify_access")) {
                    verification = .checking
                }
                .disabled(appState.isOperating || verification == .checking)
                .task(id: verification) {
                    guard verification == .checking else { return }
                    await appState.requestTabAccess()
                    // Ask First can show a system prompt asynchronously. Check again
                    // once without prompting, even if aswas never lost focus.
                    guard appState.capabilities.accessibilityPermission == .required else { return }
                    try? await Task.sleep(for: .seconds(1))
                    guard !Task.isCancelled else { return }
                    await appState.recheckPermissions()
                    verification = .missing
                }
            }
        } header: {
            Text(L10n.text("settings.finder_control_pane"))
        }
    }

    private func step<Action: View>(
        _ number: Int,
        title: String,
        detail: String,
        @ViewBuilder action: () -> Action
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "\(number).circle")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("\(number)"))
            VStack(alignment: .leading, spacing: 3) {
                Text(L10n.text(title)).fontWeight(.medium)
                Text(L10n.text(detail))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            action().fixedSize()
        }
        .padding(.vertical, 2)
    }
}
