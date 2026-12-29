import AswasCore
import Foundation

enum L10n {
    static func text(_ key: String, _ arguments: CVarArg...) -> String {
        AswasLocalization.string(key, arguments: arguments)
    }

    static func defaultWorkspaceName() -> String {
        let timestamp = Date.now.formatted(
            .dateTime.year().month().day().hour().minute().locale(AswasLocalization.language.locale)
        )
        return text("save.default_name", timestamp)
    }

    static func tabCount(_ count: Int) -> String {
        count == 1 ? text("workspace.one_tab") : text("workspace.tab_count", count)
    }

    static func summary(_ finder: FinderWorkspaceState) -> String {
        if finder.windows.count == 1 {
            return text("workspace.single_window_summary", tabCount(finder.tabCount))
        }
        return text("workspace.summary", finder.windows.count, finder.tabCount)
    }
}
