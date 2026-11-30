import Foundation
import Testing
@testable import AswasCore

struct LocalizationTests {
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
}

struct GermanLocalizationTests {
    @Test
    func resolvesGerman() {
        #expect(AswasLocalization.string("menu.restore_last", language: .german)
            == "Letzten Arbeitsbereich wiederherstellen")
        #expect(AswasLocalization.string("workspace.summary", language: .german, arguments: [3, 8])
            == "3 Fenster · 8 Tabs")
    }

    /// German strings must match an English key and its format specifiers, otherwise a
    /// stale key lingers or a mismatched argument crashes at runtime. Keys that are not
    /// translated yet fall back to English (see `fallsBackToEnglish`).
    @Test
    func germanMatchesEnglishKeysAndPlaceholders() throws {
        let english = try strings(for: "en")
        let german = try strings(for: "de")

        #expect(Set(german.keys).subtracting(english.keys).sorted() == [])
        for (key, value) in german {
            #expect(placeholders(in: value) == placeholders(in: english[key] ?? ""), "\(key)")
        }
    }

    @Test
    func fallsBackToEnglish() {
        #expect(AswasLocalization.string("no.such.key", language: .german) == "no.such.key")
        // Every current key is translated; the fallback only matters for new ones.
        #expect(AswasLocalization.string("common.ok", language: .german) == "OK")
    }

    private func strings(for localization: String) throws -> [String: String] {
        let url = try #require(AswasLocalization.resourcesBundle.url(
            forResource: "Localizable",
            withExtension: "strings",
            subdirectory: nil,
            localization: localization
        ))
        return try #require(NSDictionary(contentsOf: url) as? [String: String])
    }

    private func placeholders(in value: String) -> [String] {
        let regex = /%(?:\d+\$)?[@dDiuUxXoOfeEgGcCsSpaA]/
        return value.matches(of: regex).map { String($0.output) }
    }
}
