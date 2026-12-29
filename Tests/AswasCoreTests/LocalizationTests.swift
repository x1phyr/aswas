import Testing
@testable import AswasCore

struct LocalizationTests {
    @Test
    func finderAccessHelpNamesTheCurrentPrivacyPaneAndTarget() {
        for language in [AswasLanguage.english, .simplifiedChinese] {
            let text = AswasLocalization.string("settings.finder_control_pane", language: language)
            #expect(text.contains(language == .english ? "System & App Protection Override" : "系统与App保护覆盖"))
            let choose = AswasLocalization.string("settings.finder_choose_help", language: language)
            #expect(choose.contains(language == .english ? "Finder" : "访达"))
            #expect(choose.contains(language == .english ? "Ask First" : "先请求许可"))
            #expect(choose.contains(language == .english ? "Always" : "始终"))
            for key in [
                "settings.finder_add_help", "settings.finder_verify_help", "settings.verify_access",
                "settings.retry_save", "settings.retry_restore", "error.finder_control_capture",
                "error.finder_control_restore"
            ] {
                let value = AswasLocalization.string(key, language: language)
                #expect(value != key)
                #expect(!value.contains(language == .english ? "Accessibility" : "辅助功能"))
            }
            for key in ["settings.accessibility_instructions", "settings.accessibility_settings_unavailable"] {
                #expect(AswasLocalization.string(key, language: language) != key)
            }
        }
    }

    @Test
    func tabCaptureOnlyRequestsPermissionForMissingAccess() {
        for language in [AswasLanguage.english, .simplifiedChinese] {
            let permission = language == .english ? "Accessibility" : "辅助功能"
            let denied = AswasLocalization.string("error.tab_capture_permission_required", language: language)
            #expect(denied.contains(permission))
            let duplicate = AswasLocalization.string(
                "error.ambiguous_tab_title", language: language, arguments: ["Shared"]
            )
            #expect(duplicate.contains("Shared"))
            #expect(!duplicate.contains(permission))
            for key in ["error.tab_order_unavailable", "warning.tabs_unavailable_capture"] {
                let text = AswasLocalization.string(key, language: language)
                #expect(text != key)
                #expect(!text.contains(permission))
            }
        }
    }

    @Test
    func resolvesEnglishAndSimplifiedChinese() {
        let english = AswasLocalization.string(
            "menu.restore_last",
            language: .english
        )
        let chinese = AswasLocalization.string(
            "menu.restore_last",
            language: .simplifiedChinese
        )

        #expect(english == "Restore Last Workspace")
        #expect(chinese == "恢复上一个工作区")
    }

    @Test
    func formatsLocalizedCounts() {
        let chinese = AswasLocalization.string(
            "workspace.summary",
            language: .simplifiedChinese,
            arguments: [3, 8]
        )

        #expect(chinese == "3 个窗口 · 8 个标签页")
    }

    @Test
    func formatsSingleWindowAndFilteredCounts() {
        for language in [AswasLanguage.english, .simplifiedChinese] {
            let tab = AswasLocalization.string("workspace.one_tab", language: language)
            let summary = AswasLocalization.string(
                "workspace.single_window_summary", language: language, arguments: [tab]
            )
            let matches = AswasLocalization.string(
                "workspace.library_matches", language: language, arguments: [1, 5]
            )
            #expect(summary == (language == .english ? "1 window · 1 tab" : "1 个窗口 · 1 个标签页"))
            #expect(matches == (language == .english ? "1 of 5" : "1 / 5"))
        }
    }
}
