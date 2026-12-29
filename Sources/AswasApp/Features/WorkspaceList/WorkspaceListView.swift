import AppKit
import AswasCore
import SwiftUI

struct WorkspaceListView: View {
    @Bindable var appState: AppState
    @Environment(\.openSettings) private var openSettings
    @State private var visibility: NavigationSplitViewVisibility = .all
    @State private var selectedWorkspaceID: UUID?
    @State private var searchText = ""
    @State private var promptMode: NamePromptMode?
    @State private var draftName = ""

    var body: some View {
        let results = filteredWorkspaces
        let selection = results.first { $0.id == selectedWorkspaceID }

        NavigationSplitView(columnVisibility: $visibility) {
            library(results)
                .navigationSplitViewColumnWidth(min: 240, ideal: 288, max: 360)
        } detail: {
            detail(selection, hasResults: !results.isEmpty)
                .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                .navigationTitle(selection?.name ?? "aswas")
                .navigationSubtitle(selection.map { L10n.summary($0.finder) } ?? "")
                .toolbar { workspaceToolbar(selection) }
        }
        .onChange(of: results.map(\.id), initial: true) { _, ids in
            if let selectedWorkspaceID, ids.contains(selectedWorkspaceID) { return }
            selectedWorkspaceID = ids.first
        }
        .alert(promptTitle, isPresented: promptBinding) {
            TextField(L10n.text("common.workspace_name"), text: $draftName)
            Button(L10n.text("common.cancel"), role: .cancel) { promptMode = nil }
            Button(promptActionTitle) { submitPrompt() }
                .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        } message: {
            Text(promptMessage)
        }
        .alert(item: $appState.notice) { notice in
            Alert(
                title: Text(notice.title),
                message: Text(notice.message),
                dismissButton: .default(Text(L10n.text("common.ok")))
            )
        }
        .confirmationDialog(
            L10n.text("replace.title"),
            isPresented: replaceBinding,
            titleVisibility: .visible,
            presenting: appState.pendingReplace
        ) { pending in
            Button(L10n.text("replace.confirm"), role: .destructive) {
                Task { await appState.confirmReplace(pending) }
            }
            Button(L10n.text("common.cancel"), role: .cancel) { appState.cancelReplace() }
        } message: { _ in
            Text(replaceMessage)
        }
        .confirmationDialog(
            L10n.text("workspace.delete_title"),
            isPresented: deleteBinding,
            titleVisibility: .visible,
            presenting: appState.pendingDelete
        ) { workspace in
            Button(L10n.text("common.delete"), role: .destructive) {
                Task { await appState.deleteWorkspace(workspace) }
            }
            Button(L10n.text("common.cancel"), role: .cancel) { appState.pendingDelete = nil }
        } message: { _ in
            Text(L10n.text("workspace.delete_message"))
        }
    }

    private func library(_ results: [WorkspaceSnapshot]) -> some View {
        List(selection: $selectedWorkspaceID) {
            Section {
                ForEach(results) { workspace in
                    WorkspaceRow(workspace: workspace)
                        .tag(workspace.id)
                        .contextMenu {
                            workspaceActions(workspace, includeRestore: true)
                                .disabled(appState.isOperating)
                        }
                }
            } header: {
                HStack {
                    Text(L10n.text("workspace.library_title"))
                    Spacer()
                    Text(libraryCount(visible: results.count))
                        .fontWeight(.regular)
                }
                .padding(.trailing, 12)
                .padding(.bottom, 4)
            }
        }
        .listStyle(.sidebar)
        .searchable(text: $searchText, placement: .sidebar, prompt: L10n.text("workspace.search_prompt"))
        .overlay {
            if appState.workspaces.isEmpty {
                Text(L10n.text("empty.sidebar_description"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(24)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            permissionButton
        }
    }

    private func libraryCount(visible: Int) -> String {
        let total = appState.workspaces.count
        if total == 0 { return L10n.text("workspace.library_empty_count") }
        if visible < total { return L10n.text("workspace.library_matches", visible, total) }
        return L10n.text("workspace.library_count", total)
    }

    @ViewBuilder
    private func detail(_ selection: WorkspaceSnapshot?, hasResults: Bool) -> some View {
        if let selection {
            WorkspaceDetailView(
                workspace: selection,
                appState: appState,
                managePermissions: visibility == .detailOnly ? managePermissions : nil
            )
            .id(selection.id)
        } else if appState.workspaces.isEmpty {
            ContentUnavailableView {
                Label {
                    Text(L10n.text("empty.welcome_title"))
                        .font(.title2.bold())
                        .foregroundStyle(.primary)
                } icon: {
                    if let icon = NSImage(named: "AppIcon") {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 88, height: 88)
                    } else {
                        Image(systemName: "folder.badge.plus")
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.tint)
                    }
                }
            } description: {
                Text(L10n.text("empty.welcome_description"))
            } actions: {
                Button(L10n.text("save.current_workspace")) { beginSave(closeAfterSave: false) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(appState.isOperating)
            }
        } else if !hasResults {
            ContentUnavailableView {
                Label(L10n.text("workspace.no_results"), systemImage: "magnifyingglass")
            } description: {
                Text(L10n.text("workspace.no_results_description"))
            } actions: {
                Button(L10n.text("workspace.clear_search")) { searchText = "" }
            }
        } else {
            ContentUnavailableView {
                Label(L10n.text("workspace.select_title"), systemImage: "macwindow.on.rectangle")
            } description: {
                Text(L10n.text("workspace.select_description"))
            }
        }
    }

    @ToolbarContentBuilder
    private func workspaceToolbar(_ selection: WorkspaceSnapshot?) -> some ToolbarContent {
        if let selection {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    workspaceActions(selection)
                } label: {
                    Label(L10n.text("workspace.more_actions"), systemImage: "ellipsis.circle")
                }
                .menuIndicator(.hidden)
                .help(L10n.text("workspace.more_actions"))
                .disabled(appState.isOperating)
            }
            #if compiler(>=6.2)
            if #available(macOS 26, *) {
                ToolbarSpacer(.fixed, placement: .primaryAction)
            }
            #endif
        }

        ToolbarItem(placement: .primaryAction) {
            Menu {
                Button(L10n.text("menu.save_current")) { beginSave(closeAfterSave: false) }
                Button(L10n.text("menu.save_close")) { beginSave(closeAfterSave: true) }
            } label: {
                Label(L10n.text("save.current_workspace"), systemImage: "plus")
                    .labelStyle(.titleAndIcon)
            } primaryAction: {
                beginSave(closeAfterSave: false)
            }
            .keyboardShortcut("s")
            .help(L10n.text("save.message"))
            .disabled(appState.isOperating)
        }
    }

    @ViewBuilder
    private func workspaceActions(_ workspace: WorkspaceSnapshot, includeRestore: Bool = false) -> some View {
        if includeRestore {
            Button(L10n.text("workspace.detail_restore_open")) {
                Task { await appState.requestRestore(workspace, mode: .open) }
            }
            Button(L10n.text("workspace.detail_restore_replace")) {
                Task { await appState.requestRestore(workspace, mode: .replace) }
            }
            Divider()
        }
        Button(L10n.text("workspace.detail_update")) {
            Task { await appState.updateWorkspace(workspace) }
        }
        .help(L10n.text("workspace.detail_update_help"))
        Button(L10n.text("workspace.detail_update_close")) {
            Task { await appState.updateWorkspaceAndClose(workspace) }
        }
        .help(L10n.text("workspace.detail_update_close_help"))
        Divider()
        Button(L10n.text("workspace.rename")) { beginRename(workspace) }
        Button(L10n.text("workspace.delete"), role: .destructive) {
            appState.pendingDelete = workspace
        }
    }

    private var permissionButton: some View {
        let ready = appState.capabilities.canRestoreTabs
        return Button(action: managePermissions) {
            HStack(spacing: 8) {
                Image(systemName: ready ? "checkmark.shield" : "exclamationmark.triangle.fill")
                    .foregroundStyle(ready ? Color.secondary : .orange)
                Text(L10n.text(ready ? "workspace.permissions_ready" : "workspace.permissions_attention"))
                    .lineLimit(2)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .font(.callout)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.accessoryBar)
        .help(L10n.text("workspace.manage_permissions"))
        .padding(10)
    }

    private func managePermissions() {
        appState.settingsTab = .permissions
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
    }

    private var filteredWorkspaces: [WorkspaceSnapshot] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return appState.workspaces }
        let pathQuery = query.hasPrefix("~/") ? (query as NSString).expandingTildeInPath : query
        return appState.workspaces.filter { workspace in
            workspace.name.localizedCaseInsensitiveContains(query)
                || workspace.finder.windows.contains { window in
                    window.tabs.contains { tab in
                        tab.path.localizedCaseInsensitiveContains(pathQuery)
                            || tab.displayName?.localizedCaseInsensitiveContains(query) == true
                    }
                }
        }
    }

    private var promptBinding: Binding<Bool> {
        Binding(
            get: { promptMode != nil },
            set: { if !$0 { promptMode = nil } }
        )
    }

    private var replaceBinding: Binding<Bool> {
        Binding(
            get: { appState.pendingReplace != nil },
            set: { if !$0 { appState.cancelReplace() } }
        )
    }

    private var deleteBinding: Binding<Bool> {
        Binding(
            get: { appState.pendingDelete != nil },
            set: { if !$0 { appState.pendingDelete = nil } }
        )
    }

    private var replaceMessage: String {
        guard let pending = appState.pendingReplace else { return "" }
        let paths = pending.preview.state.windows.compactMap { $0.selectedTab?.path }
        let preview = paths.prefix(4).map { PathNormalizer.abbreviateHome($0) }.joined(separator: "\n")
        let suffix = paths.count > 4
            ? L10n.text("replace.more", paths.count - 4)
            : ""
        return L10n.text(
            "replace.preview",
            paths.count,
            pending.workspace.name,
            preview,
            suffix
        )
    }

    private var promptTitle: String {
        switch promptMode {
        case .save(false): L10n.text("save.title")
        case .save(true): L10n.text("save.close_title")
        case .rename: L10n.text("workspace.rename_title")
        case nil: L10n.text("common.workspace_name")
        }
    }

    private var promptActionTitle: String {
        switch promptMode {
        case .save(false): L10n.text("common.save")
        case .save(true): L10n.text("save.close_title")
        case .rename: L10n.text("common.rename")
        case nil: L10n.text("common.ok")
        }
    }

    private var promptMessage: String {
        switch promptMode {
        case .save(true): L10n.text("save.close_message")
        case .save(false): L10n.text("save.only_readable")
        case .rename: L10n.text("workspace.rename_message")
        case nil: ""
        }
    }

    private func beginSave(closeAfterSave: Bool) {
        draftName = L10n.defaultWorkspaceName()
        promptMode = .save(closeAfterSave)
    }

    private func beginRename(_ workspace: WorkspaceSnapshot) {
        draftName = workspace.name
        promptMode = .rename(workspace)
    }

    private func submitPrompt() {
        let mode = promptMode
        promptMode = nil
        switch mode {
        case let .save(closeAfterSave):
            Task { await appState.saveWorkspace(named: draftName, closeAfterSave: closeAfterSave) }
        case let .rename(workspace):
            Task { await appState.renameWorkspace(workspace, to: draftName) }
        case nil:
            break
        }
    }
}

private enum NamePromptMode {
    case save(Bool)
    case rename(WorkspaceSnapshot)
}
