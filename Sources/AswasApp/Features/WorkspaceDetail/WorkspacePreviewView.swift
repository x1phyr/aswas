import AppKit
import AswasCore
import SwiftUI
import UniformTypeIdentifiers

struct WorkspacePreviewView: View {
    let workspace: WorkspaceSnapshot
    let appState: AppState

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .firstTextBaseline) {
                    Text(L10n.text("workspace.window_preview"))
                        .font(.title2.bold())
                    Spacer()
                    WorkspaceSavedTimeText(date: workspace.updatedAt)
                        .foregroundStyle(.secondary)
                        .font(.callout)
                }
                ForEach(Array(workspace.finder.windows.enumerated()), id: \.element.id) { index, window in
                    WindowPreviewSection(
                        index: index,
                        window: window,
                        isOperating: appState.isOperating
                    ) {
                        Task { await appState.openWindow(window, from: workspace) }
                    }
                }
            }
            .padding(24)
        }
    }
}

private struct WindowPreviewSection: View {
    let index: Int
    let window: FinderWindowState
    let isOperating: Bool
    let openWindow: () -> Void
    @State private var isExpanded = true

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            GroupBox {
                VStack(spacing: 0) {
                    ForEach(Array(window.tabs.enumerated()), id: \.element.id) { tabIndex, tab in
                        if tabIndex > 0 { Divider().padding(.leading, 40) }
                        FolderRow(tab: tab, isSelected: tabIndex == window.selectedTabIndex)
                    }
                }
                .padding(.horizontal, 6)
            }
            .padding(.top, 5)
        } label: {
            HStack(spacing: 10) {
                Text(L10n.text("common.window_number", index + 1))
                    .font(.headline)
                    .fixedSize()
                Text(L10n.tabCount(window.tabs.count))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                if !isExpanded, let selected = window.selectedTab {
                    Text(PathNormalizer.abbreviateHome(selected.path))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .foregroundStyle(.secondary)
                } else if let viewMode {
                    Label(viewMode.title, systemImage: viewMode.icon)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button(L10n.text("workspace.open_window"), action: openWindow)
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(isOperating)
                    .help(L10n.text("workspace.open_window_help"))
            }
            .font(.callout)
        }
    }

    private var viewMode: (title: String, icon: String)? {
        switch window.viewMode {
        case .icon: (L10n.text("workspace.view_icon"), "square.grid.2x2")
        case .list: (L10n.text("workspace.view_list"), "list.bullet")
        case .column: (L10n.text("workspace.view_column"), "rectangle.split.3x1")
        case .gallery: (L10n.text("workspace.view_gallery"), "rectangle.grid.1x2")
        case .unknown, nil: nil
        }
    }
}

private struct FolderRow: View {
    let tab: FinderTabState
    let isSelected: Bool
    @Environment(\.scenePhase) private var scenePhase
    @State private var isAvailable: Bool?

    private var title: String {
        if let name = tab.displayName, !name.isEmpty { return name }
        return URL(fileURLWithPath: tab.path).lastPathComponent
    }

    var body: some View {
        HStack(spacing: 12) {
            if isAvailable == false {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .frame(width: 28)
                    .accessibilityLabel(L10n.text("workspace.folder_unavailable"))
                    .help(L10n.text("workspace.folder_unavailable"))
            } else {
                Image(nsImage: NSWorkspace.shared.icon(for: .folder))
                    .resizable()
                    .frame(width: 28, height: 28)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                Text(PathNormalizer.abbreviateHome(tab.path))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .help(tab.path)

            Spacer(minLength: 0)
            if isSelected {
                Label {
                    Text(L10n.text("workspace.selected_tab"))
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
                .foregroundStyle(.secondary)
                .font(.caption.weight(.medium))
                .fixedSize()
            }

            Button {
                NSWorkspace.shared.open(URL(fileURLWithPath: tab.path))
            } label: {
                Label(L10n.text("workspace.open_finder"), systemImage: "arrow.up.forward.square")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .disabled(isAvailable == false)
            .help(L10n.text("workspace.open_finder"))
        }
        .padding(.vertical, 7)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            let available = await FileSystemPathAvailabilityChecker().isAccessibleDirectory(tab.path)
            if !Task.isCancelled { isAvailable = available }
        }
    }
}
