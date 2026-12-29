import Testing
@testable import AswasCore

struct FinderAccessibilityTests {
    @Test(arguments: [false, true], [FinderAccessFlow.accessibility, .finderControl])
    func checksAndRequestsUseTheSameFinderScope(prompt: Bool, flow: FinderAccessFlow) {
        // Inspect the actual options without requesting any system permissions in tests.
        let options = FinderAccessibility.trustOptions(prompt: prompt, flow: flow)
        #expect(options["AXTrustedCheckOptionPrompt"] as? Bool == prompt)
        let target = options["AXTrustedCheckOptionTargetBundleIdentifier"]
        if flow == .finderControl {
            #expect(target as? String == "com.apple.finder")
        } else {
            #expect(target == nil)
        }
    }

    @Test
    func runningSystemChoosesMatchingGuideAndPermissionScope() {
        let options = FinderAccessibility.trustOptions(prompt: false)
        if #available(macOS 27.3, *) {
            #expect(FinderAccessFlow.current == .finderControl)
            #expect(options["AXTrustedCheckOptionTargetBundleIdentifier"] as? String == "com.apple.finder")
        } else {
            #expect(FinderAccessFlow.current == .accessibility)
            #expect(options["AXTrustedCheckOptionTargetBundleIdentifier"] == nil)
        }
    }
}
