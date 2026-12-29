import AppKit
import AswasCore
import Foundation
import Observation
import ServiceManagement

struct UserFacingNotice: Identifiable, Equatable {
    let id = UUID()
    var title: String
    var message: String
}

struct PendingReplace: Equatable {
    var workspace: WorkspaceSnapshot
    var preview: FinderCaptureResult
}

struct PendingMenuSave: Equatable {
    let id = UUID()
    var closeAfterSave: Bool
    var suggestedName: String
}

enum InterruptedTabOperation {
    case save, restore
}

@MainActor
@Observable
final class AppState {
    var workspaces: [WorkspaceSnapshot] = []
    var settingsTab: SettingsTab = .general
    var interruptedTabOperation: InterruptedTabOperation?
    var isOperating = false
    private(set) var accessibilitySettingsOpenFailed = false
    var notice: UserFacingNotice?
    var pendingMenuSave: PendingMenuSave?
    var pendingReplace: PendingReplace?
    var pendingDelete: WorkspaceSnapshot?
    var capabilities = FinderCapabilities(
        automationPermission: .notDetermined,
        accessibilityPermission: .required,
        canCaptureWindows: false,
        canRestoreWindows: false,
        canCaptureTabs: false,
        canRestoreTabs: false
    )

    @ObservationIgnored private let integration: FinderAppleScriptIntegration
    @ObservationIgnored private let libraryService: WorkspaceLibraryService
    @ObservationIgnored private let captureService: WorkspaceCaptureService
    @ObservationIgnored private let restoreService: WorkspaceRestoreService
    @ObservationIgnored private let saveAndCloseService: SaveAndCloseService
    @ObservationIgnored let workspaceDataDirectory: URL

    init() {
        let rootDirectory = (try? JSONWorkspaceRepository.defaultRootDirectory())
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/aswas", isDirectory: true)
        let repository = JSONWorkspaceRepository(rootDirectory: rootDirectory)
        let integration = FinderAppleScriptIntegration()
        let captureService = WorkspaceCaptureService(
            integration: integration,
            repository: repository
        )

        self.workspaceDataDirectory = rootDirectory
        self.integration = integration
        self.libraryService = WorkspaceLibraryService(repository: repository)
        self.captureService = captureService
        self.restoreService = WorkspaceRestoreService(
            integration: integration,
            repository: repository
        )
        self.saveAndCloseService = SaveAndCloseService(
            captureService: captureService,
            integration: integration
        )
    }

    func refresh() async {
        do {
            workspaces = try await libraryService.list()
            capabilities = await integration.checkCapabilities()
        } catch {
            showError(error)
        }
    }

    func requestAutomationPermission() async {
        isOperating = true
        let status = await integration.requestAutomationPermission()
        isOperating = false
        capabilities = await integration.checkCapabilities()
        if status != .granted {
            notice = UserFacingNotice(
                title: L10n.text("notice.permission_title"),
                message: L10n.text("notice.permission_message")
            )
        }
    }

    func requestTabAccess() async {
        guard beginOperation() else { return }
        defer { endOperation() }
        // On 27.3+ only an explicit verification can prompt for temporary
        // Finder control. Opening the guide and returning to it are passive.
        _ = await integration.requestAccessibilityPermission()
        await recheckPermissions()
    }

    func recheckPermissions() async {
        capabilities = await integration.checkCapabilities()
        if capabilities.accessibilityPermission == .granted {
            accessibilitySettingsOpenFailed = false
        }
    }

    func openAccessibilitySettings() {
        let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        )
        accessibilitySettingsOpenFailed = url.map { NSWorkspace.shared.open($0) } != true
    }

    private func showFinderAccessGuide(for operation: InterruptedTabOperation) {
        interruptedTabOperation = operation
        settingsTab = .permissions
        NotificationCenter.default.post(name: .aswasShowPermissions, object: nil)
    }

    func saveWorkspace(named name: String, closeAfterSave: Bool) async {
        guard beginOperation() else { return }
        defer { endOperation() }
        do {
            if closeAfterSave {
                let result = try await saveAndCloseService.createWorkspaceAndClose(named: name)
                await refreshAfterOperation()
                notice = UserFacingNotice(
                    title: L10n.text("notice.saved_close_title", result.workspace.name),
                    message: L10n.text(
                        "notice.saved_close_message",
                        result.workspace.finder.windows.count,
                        result.closedWindowCount,
                        warningSuffix(result.warnings, errors: result.errors)
                    )
                )
            } else {
                let result = try await captureService.createWorkspace(named: name)
                await refreshAfterOperation()
                notice = UserFacingNotice(
                    title: L10n.text("notice.saved_title", result.workspace.name),
                    message: L10n.text(
                        "notice.saved_message",
                        result.workspace.finder.windows.count,
                        result.workspace.finder.tabCount,
                        warningSuffix(result.warnings, errors: [])
                    )
                )
            }
        } catch {
            showError(error)
        }
    }

    func updateWorkspace(_ workspace: WorkspaceSnapshot) async {
        guard beginOperation() else { return }
        defer { endOperation() }
        do {
            let result = try await captureService.updateWorkspace(id: workspace.id)
            await refreshAfterOperation()
            notice = UserFacingNotice(
                title: L10n.text("notice.updated_title", result.workspace.name),
                message: L10n.text(
                    "notice.updated_message",
                    result.workspace.finder.windows.count,
                    warningSuffix(result.warnings, errors: [])
                )
            )
        } catch {
            showError(error)
        }
    }

    func updateWorkspaceAndClose(_ workspace: WorkspaceSnapshot) async {
        guard beginOperation() else { return }
        defer { endOperation() }
        do {
            let result = try await saveAndCloseService.updateWorkspaceAndClose(id: workspace.id)
            await refreshAfterOperation()
            notice = UserFacingNotice(
                title: L10n.text("notice.updated_close_title", result.workspace.name),
                message: L10n.text(
                    "notice.updated_close_message",
                    result.closedWindowCount,
                    warningSuffix(result.warnings, errors: result.errors)
                )
            )
        } catch {
            showError(error)
        }
    }

    func renameWorkspace(_ workspace: WorkspaceSnapshot, to name: String) async {
        guard beginOperation() else { return }
        defer { endOperation() }
        do {
            _ = try await libraryService.rename(id: workspace.id, to: name)
            await refreshAfterOperation()
        } catch {
            showError(error)
        }
    }

    func deleteWorkspace(_ workspace: WorkspaceSnapshot) async {
        guard beginOperation() else { return }
        pendingDelete = nil
        defer { endOperation() }
        do {
            try await libraryService.delete(id: workspace.id)
            await refreshAfterOperation()
        } catch {
            showError(error)
        }
    }

    func requestRestore(_ workspace: WorkspaceSnapshot, mode: RestoreMode) async {
        guard await prepareTabRestoreIfNeeded(for: workspace) else { return }

        if mode == .replace {
            guard beginOperation() else { return }
            defer { endOperation() }
            do {
                let preview = try await restoreService.previewReplace()
                pendingReplace = PendingReplace(workspace: workspace, preview: preview)
            } catch FinderIntegrationError.noReadableWindows {
                endOperation()
                await performRestore(workspace, mode: .open)
            } catch {
                showError(error)
            }
        } else {
            await performRestore(workspace, mode: .open)
        }
    }

    func openWindow(_ window: FinderWindowState, from workspace: WorkspaceSnapshot) async {
        guard await prepareTabRestoreIfNeeded(for: window) else { return }
        guard beginOperation() else { return }
        defer { endOperation() }
        do {
            let result = try await restoreService.restore(window: window)
            notice = UserFacingNotice(
                title: L10n.text("notice.window_opened_title"),
                message: L10n.text(
                    "notice.window_opened_message",
                    result.restoredTabCount,
                    workspace.name,
                    warningSuffix(result.warnings, errors: result.errors)
                )
            )
        } catch {
            showError(error)
        }
    }

    func confirmReplace(_ pending: PendingReplace) async {
        pendingReplace = nil
        await performRestore(pending.workspace, mode: .replace)
    }

    func cancelReplace() {
        pendingReplace = nil
    }

    func openWorkspaceDataFolder() {
        NSWorkspace.shared.open(workspaceDataDirectory)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            showError(error)
        }
    }

    private func performRestore(_ workspace: WorkspaceSnapshot, mode: RestoreMode) async {
        guard beginOperation() else { return }
        defer { endOperation() }
        do {
            let result = try await restoreService.restore(id: workspace.id, mode: mode)
            notice = UserFacingNotice(
                title: L10n.text("notice.restored_title", workspace.name),
                message: L10n.text(
                    "notice.restored_message",
                    result.restoredWindowCount,
                    result.restoredTabCount,
                    warningSuffix(result.warnings, errors: result.errors)
                )
            )
        } catch {
            showError(error)
        }
    }

    private func prepareTabRestoreIfNeeded(for workspace: WorkspaceSnapshot) async -> Bool {
        guard workspace.finder.windows.contains(where: { $0.tabs.count > 1 }) else {
            return true
        }

        return await prepareTabRestore()
    }

    private func prepareTabRestoreIfNeeded(for window: FinderWindowState) async -> Bool {
        guard window.tabs.count > 1 else { return true }
        return await prepareTabRestore()
    }

    private func prepareTabRestore() async -> Bool {
        await recheckPermissions()
        if capabilities.accessibilityPermission == .required {
            if FinderAccessFlow.current == .finderControl {
                showFinderAccessGuide(for: .restore)
                return false
            }
            await requestTabAccess()
            guard capabilities.accessibilityPermission == .granted else { return false }
        }
        if capabilities.automationPermission != .granted {
            await requestAutomationPermission()
        }
        return capabilities.canRestoreTabs
    }

    private func beginOperation() -> Bool {
        guard !isOperating else {
            notice = UserFacingNotice(
                title: L10n.text("notice.operation_title"),
                message: L10n.text("notice.operation_message")
            )
            return false
        }
        isOperating = true
        return true
    }

    private func endOperation() {
        isOperating = false
    }

    private func refreshAfterOperation() async {
        do {
            workspaces = try await libraryService.list()
        } catch {
            showError(error)
        }
    }

    private func warningSuffix(
        _ warnings: [WorkspaceWarning],
        errors: [WorkspaceOperationError]
    ) -> String {
        let issueCount = warnings.count + errors.count
        guard issueCount > 0 else { return "" }
        let messages = warnings.map(\.message) + errors.map(\.message)
        var uniqueMessages: [String] = []
        for message in messages where !uniqueMessages.contains(message) {
            uniqueMessages.append(message)
        }
        let details = uniqueMessages.prefix(3).map { "• \($0)" }.joined(separator: "\n")
        return L10n.text("common.attention_count", issueCount)
            + (details.isEmpty ? "" : "\n\(details)")
    }

    private func showError(_ error: Error) {
        if FinderAccessFlow.current == .finderControl, let error = error as? FinderIntegrationError {
            switch error {
            case .tabCapturePermissionRequired:
                return showFinderAccessGuide(for: .save)
            case .accessibilityPermissionRequired:
                return showFinderAccessGuide(for: .restore)
            default:
                break
            }
        }
        notice = UserFacingNotice(
            title: L10n.text("notice.error_title"),
            message: (error as? LocalizedError)?.errorDescription
                ?? L10n.text("notice.unknown_error")
        )
    }
}
