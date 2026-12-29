import AppKit
import ApplicationServices
import Foundation

struct FinderCapturedTabSnapshot: Equatable, Sendable {
    var windowIDs: [Int]
    var tabs: [FinderTabState]
    var selectedTabIndex: Int
}

struct FinderAccessibilityWindowDescriptor: Equatable, Sendable {
    var frame: CodableRect?
    var tabTitles: [String]
    var selectedTabIndex: Int?
    var selectedFolderPath: String?
}

struct FinderTabCapture: Sendable {
    var snapshots: [FinderCapturedTabSnapshot] = []
    var issue: FinderTabCaptureIssue?
}

/// Matches physical Accessibility windows to the window-like entries
/// returned for individual tabs by Finder's AppleScript dictionary.
enum FinderCapturedTabMatcher {
    private static let maximumAnchorDistance = 240.0

    static func match(
        windows: [FinderCapturedWindowPayload],
        descriptors: [FinderAccessibilityWindowDescriptor]
    ) -> FinderTabCapture {
        var remaining = windows
        var groups: [AnchoredWindow] = []
        var result = FinderTabCapture()

        // A selected tab has live bounds. Reserve all of them first so an inactive
        // tab with stale bounds cannot take a different window's selected entry.
        for descriptor in descriptors {
            let titles = descriptor.tabTitles
            guard let selected = descriptor.selectedTabIndex, titles.indices.contains(selected),
                  !titles.contains("") else {
                if titles.count > 1, result.issue == nil { result.issue = .incomplete }
                continue
            }
            let title = titles[selected]
            let candidates = remaining.filter { $0.name == title }
            guard let anchor = bestAnchor(for: descriptor, candidates: candidates) else {
                if titles.count > 1, result.issue == nil {
                    result.issue = candidates.count > 1 ? .ambiguousTitle(title) : .incomplete
                }
                continue
            }
            groups.append(AnchoredWindow(titles: titles, selected: selected, anchor: anchor))
            remaining.removeAll { $0.id == anchor.id }
        }

        // Resolving a duplicate by bounds in one window can leave a unique
        // candidate for a previously ambiguous tab in another window.
        var previousCount: Int
        repeat {
            previousCount = remaining.count
            for index in groups.indices {
                groups[index].matchInactiveTabs(in: &remaining)
            }
        } while remaining.count < previousCount

        for group in groups {
            if let missing = group.ordered.firstIndex(where: { $0 == nil }) {
                let title = group.titles[missing]
                let matches = remaining.filter { $0.name == title }
                if result.issue == nil {
                    result.issue = matches.count > 1 ? .ambiguousTitle(title) : .incomplete
                }
                continue
            }
            let resolved = group.ordered.compactMap { $0 }
            result.snapshots.append(
                FinderCapturedTabSnapshot(
                    windowIDs: resolved.map(\.id),
                    tabs: resolved.map(tabState),
                    selectedTabIndex: group.selected
                )
            )
        }
        return result
    }

    private struct AnchoredWindow {
        let titles: [String]
        let selected: Int
        let anchor: FinderCapturedWindowPayload
        var ordered: [FinderCapturedWindowPayload?]

        init(titles: [String], selected: Int, anchor: FinderCapturedWindowPayload) {
            self.titles = titles
            self.selected = selected
            self.anchor = anchor
            ordered = Array(repeating: nil, count: titles.count)
            ordered[selected] = anchor
        }

        mutating func matchInactiveTabs(in remaining: inout [FinderCapturedWindowPayload]) {
            for index in titles.indices where ordered[index] == nil {
                let title = titles[index]
                let candidates = remaining.filter { $0.name == title }
                let repeated = titles.indices.contains {
                    $0 != index && $0 != selected && titles[$0] == title
                }
                guard let match = matchInactiveTab(
                    anchor: anchor, candidates: candidates, repeatedInWindow: repeated
                ) else { continue }
                ordered[index] = match
                remaining.removeAll { $0.id == match.id }
            }
        }
    }

    private static func bestAnchor(
        for descriptor: FinderAccessibilityWindowDescriptor,
        candidates: [FinderCapturedWindowPayload]
    ) -> FinderCapturedWindowPayload? {
        var best = candidates
        if let expectedFrame = descriptor.frame {
            let ranked = candidates.map { ($0, frameDistance($0, expectedFrame)) }
            guard let minimum = ranked.map(\.1).min(), minimum <= maximumAnchorDistance else { return nil }
            best = ranked.filter { $0.1 == minimum }.map(\.0)
        }

        // AXDocument, when present, identifies only the selected folder.
        // Never let it override the live frame or supply a missing script path.
        if candidates.count > 1, let path = descriptor.selectedFolderPath {
            let selectedPath = PathNormalizer.normalize(path)
            best = best.filter { PathNormalizer.normalize($0.path) == selectedPath }
        }

        // A tied choice is safe only when it cannot change the saved path,
        // frame or view mode. Every Finder ID is still consumed exactly once.
        guard let first = best.first, best.dropFirst().allSatisfy({
            $0.bounds == first.bounds && $0.viewMode == first.viewMode && sameFolder($0, first)
        }) else { return nil }
        return first
    }

    private static func matchInactiveTab(
        anchor: FinderCapturedWindowPayload,
        candidates: [FinderCapturedWindowPayload],
        repeatedInWindow: Bool
    ) -> FinderCapturedWindowPayload? {
        guard let first = candidates.first else { return nil }
        if candidates.count == 1 { return first }

        // A frame may identify a window, but never the relative order of two
        // inactive tabs with the same title inside that window.
        let matchingBounds = candidates.filter { FinderCapturedWindowGrouper.haveMatchingBounds($0, anchor) }
        if !repeatedInWindow, matchingBounds.count == 1 { return matchingBounds[0] }
        guard candidates.dropFirst().allSatisfy({ sameFolder($0, first) }) else { return nil }
        return matchingBounds.first ?? first
    }

    private static func sameFolder(
        _ lhs: FinderCapturedWindowPayload, _ rhs: FinderCapturedWindowPayload
    ) -> Bool {
        PathNormalizer.normalize(lhs.path) == PathNormalizer.normalize(rhs.path)
    }

    private static func frameDistance(
        _ window: FinderCapturedWindowPayload,
        _ frame: CodableRect
    ) -> Double {
        guard window.bounds.count == 4 else { return .greatestFiniteMagnitude }
        return abs(window.bounds[0] - frame.x)
            + abs(window.bounds[1] - frame.y)
            + abs((window.bounds[2] - window.bounds[0]) - frame.width)
            + abs((window.bounds[3] - window.bounds[1]) - frame.height)
    }

    private static func tabState(from window: FinderCapturedWindowPayload) -> FinderTabState {
        FinderTabState(
            path: PathNormalizer.normalize(window.path),
            displayName: window.name.isEmpty ? nil : window.name
        )
    }
}

struct FinderTabRestoreOutcome: Equatable, Sendable {
    var restoredAdditionalTabs: Int
    var failedPaths: [String]
    var selectedTabRestored: Bool
}

/// Adds Finder tab fidelity through the public macOS Accessibility API.
///
/// Finder exposes each tab as an AppleScript window. The controller reads the tab strip
/// without changing it, then uses its titles, order, and selected value to regroup those
/// AppleScript entries into physical Finder windows.
/// All callers are serialized by `FinderAppleScriptIntegration`.
final class FinderAccessibilityTabController: @unchecked Sendable {
    typealias FrontWindowTargetSetter = @Sendable (String) async throws -> Bool

    private let tabChangeDelayNanoseconds: UInt64 = 300_000_000

    func captureTabs(
        for windows: [FinderCapturedWindowPayload]
    ) -> FinderTabCapture {
        guard FinderAccessibility.isTrusted() else { return FinderTabCapture(issue: .accessibilityRequired) }
        guard let context = finderContext() else { return FinderTabCapture() }
        let descriptors = context.windows.compactMap(windowDescriptor)
        return FinderCapturedTabMatcher.match(windows: windows, descriptors: descriptors)
    }

    func restoreAdditionalTabs(
        paths: [String],
        selectedTabIndex: Int,
        expectedWindowFrame: CodableRect?,
        setFrontWindowTarget: @escaping FrontWindowTargetSetter
    ) async -> FinderTabRestoreOutcome {
        guard FinderAccessibility.isTrusted(), let context = finderContext() else {
            return FinderTabRestoreOutcome(
                restoredAdditionalTabs: 0,
                failedPaths: paths,
                selectedTabRestored: selectedTabIndex == 0
            )
        }

        // AppleScript can create the window while aswas is still the active app.
        // Explicitly focus the just-created Finder window before sending Command-T;
        // otherwise the shortcut may be delivered to aswas and no tab is created.
        if let targetWindow = restoreTargetWindow(
            expectedFrame: expectedWindowFrame,
            in: context.windows
        ) {
            focus(window: targetWindow)
        }
        context.application.activate(options: [])
        await waitForFinderTabChange()

        var restoredCount = 0
        var failedPaths: [String] = []

        for path in paths {
            guard postCommandKey(virtualKey: 17) else {
                failedPaths.append(path)
                continue
            }
            await waitForFinderTabChange()
            do {
                if try await setFrontWindowTarget(path) {
                    restoredCount += 1
                } else {
                    failedPaths.append(path)
                    _ = postCommandKey(virtualKey: 13) // Command-W closes only the failed new tab.
                    await waitForFinderTabChange()
                }
            } catch {
                failedPaths.append(path)
                _ = postCommandKey(virtualKey: 13)
                await waitForFinderTabChange()
            }
        }

        let selectedRestored = selectTab(at: selectedTabIndex, in: context.element)
        if selectedRestored {
            await waitForFinderTabChange()
        }
        return FinderTabRestoreOutcome(
            restoredAdditionalTabs: restoredCount,
            failedPaths: failedPaths,
            selectedTabRestored: selectedRestored
        )
    }

    private func finderContext() -> FinderContext? {
        guard let application = NSRunningApplication.runningApplications(
            withBundleIdentifier: FinderAccessibility.bundleIdentifier
        ).first else {
            return nil
        }
        let element = AXUIElementCreateApplication(application.processIdentifier)
        guard let windows: [AXUIElement] = attribute(element, kAXWindowsAttribute as String) else {
            return nil
        }
        return FinderContext(application: application, element: element, windows: windows)
    }

    private func windowDescriptor(_ window: AXUIElement) -> FinderAccessibilityWindowDescriptor? {
        let frame = windowFrame(window)
        let document: String? = attribute(window, kAXDocumentAttribute as String)
        let selectedFolderPath = document.flatMap { value -> String? in
            guard let url = URL(string: value), url.isFileURL, url.path.hasPrefix("/") else { return nil }
            return url.path
        }
        if let tabGroup = firstDescendant(
            of: window,
            matchingRole: kAXTabGroupRole as String
        ) {
            let tabElements = tabs(in: tabGroup)
            let titles: [String] = tabElements.map {
                attribute($0, kAXTitleAttribute as String) ?? ""
            }
            let selected = tabElements.indices.filter { isSelected(tabElements[$0]) }
            let selectedIndex = selected.count == 1 ? selected.first : nil
            return FinderAccessibilityWindowDescriptor(
                frame: frame,
                tabTitles: titles,
                selectedTabIndex: titles.count == 1 ? 0 : selectedIndex,
                selectedFolderPath: selectedFolderPath
            )
        }

        guard let title: String = attribute(window, kAXTitleAttribute as String),
              !title.isEmpty else {
            return nil
        }
        return FinderAccessibilityWindowDescriptor(
            frame: frame,
            tabTitles: [title],
            selectedTabIndex: 0,
            selectedFolderPath: selectedFolderPath
        )
    }

    private func windowFrame(_ window: AXUIElement) -> CodableRect? {
        guard let position = pointAttribute(window, kAXPositionAttribute as String),
              let size = sizeAttribute(window, kAXSizeAttribute as String) else {
            return nil
        }
        return CodableRect(
            x: position.x,
            y: position.y,
            width: size.width,
            height: size.height
        )
    }

    private func windowDistance(
        _ window: AXUIElement,
        expectedPosition: CGPoint,
        expectedSize: CGSize
    ) -> CGFloat {
        guard let position = pointAttribute(window, kAXPositionAttribute as String),
              let size = sizeAttribute(window, kAXSizeAttribute as String) else {
            return .greatestFiniteMagnitude
        }
        return abs(position.x - expectedPosition.x)
            + abs(position.y - expectedPosition.y)
            + abs(size.width - expectedSize.width)
            + abs(size.height - expectedSize.height)
    }

    private func selectTab(at index: Int, in applicationElement: AXUIElement) -> Bool {
        guard let focusedWindow: AXUIElement = attribute(
            applicationElement,
            kAXFocusedWindowAttribute as String
        ), let tabGroup = firstDescendant(
            of: focusedWindow,
            matchingRole: kAXTabGroupRole as String
        ) else {
            return index == 0
        }
        let buttons = tabs(in: tabGroup)
        guard buttons.indices.contains(index) else { return false }
        return select(tab: buttons[index])
    }

    private func restoreTargetWindow(
        expectedFrame: CodableRect?,
        in windows: [AXUIElement]
    ) -> AXUIElement? {
        guard let expectedFrame else { return windows.first }
        let expectedPosition = CGPoint(x: expectedFrame.x, y: expectedFrame.y)
        let expectedSize = CGSize(width: expectedFrame.width, height: expectedFrame.height)
        return windows.min { lhs, rhs in
            windowDistance(
                lhs,
                expectedPosition: expectedPosition,
                expectedSize: expectedSize
            ) < windowDistance(
                rhs,
                expectedPosition: expectedPosition,
                expectedSize: expectedSize
            )
        }
    }

    private func focus(window: AXUIElement) {
        _ = AXUIElementSetAttributeValue(
            window,
            kAXMainAttribute as CFString,
            kCFBooleanTrue
        )
        _ = AXUIElementSetAttributeValue(
            window,
            kAXFocusedAttribute as CFString,
            kCFBooleanTrue
        )
        _ = AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }

    private func select(tab: AXUIElement) -> Bool {
        if AXUIElementPerformAction(tab, kAXPressAction as CFString) == .success {
            return true
        }
        return AXUIElementSetAttributeValue(
            tab,
            kAXValueAttribute as CFString,
            kCFBooleanTrue
        ) == .success
    }

    private func firstDescendant(of root: AXUIElement, matchingRole role: String) -> AXUIElement? {
        descendants(of: root).first { elementRole($0) == role }
    }

    private func descendants(of root: AXUIElement) -> [AXUIElement] {
        var result: [AXUIElement] = []
        var queue: [AXUIElement] = [root]
        var cursor = 0
        while cursor < queue.count, result.count < 2_000 {
            let element = queue[cursor]
            cursor += 1
            guard let children: [AXUIElement] = attribute(element, kAXChildrenAttribute as String) else {
                continue
            }
            result.append(contentsOf: children)
            queue.append(contentsOf: children)
        }
        return result
    }

    private func isTabButton(_ element: AXUIElement) -> Bool {
        let role = elementRole(element)
        let subrole: String? = attribute(element, kAXSubroleAttribute as String)
        return role == (kAXRadioButtonRole as String)
            || role == "AXTabButton"
            || subrole == "AXTabButton"
    }

    private func tabs(in tabGroup: AXUIElement) -> [AXUIElement] {
        let explicitTabs: [AXUIElement]? = attribute(
            tabGroup,
            kAXTabsAttribute as String
        )
        return explicitTabs ?? descendants(of: tabGroup).filter(isTabButton)
    }

    private func isSelected(_ element: AXUIElement) -> Bool {
        if let selected: NSNumber = attribute(element, kAXSelectedAttribute as String) {
            return selected.boolValue
        }
        guard let value: AnyObject = rawAttribute(element, kAXValueAttribute as String) else {
            return false
        }
        if let number = value as? NSNumber { return number.boolValue }
        if let string = value as? String {
            return ["1", "true", "on", "selected"].contains(string.lowercased())
        }
        return false
    }

    private func elementRole(_ element: AXUIElement) -> String? {
        attribute(element, kAXRoleAttribute as String)
    }

    private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
        rawAttribute(element, name) as? T
    }

    private func rawAttribute(_ element: AXUIElement, _ name: String) -> AnyObject? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else {
            return nil
        }
        return value
    }

    private func pointAttribute(_ element: AXUIElement, _ name: String) -> CGPoint? {
        guard let raw = rawAttribute(element, name), CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        var point = CGPoint.zero
        guard AXValueGetValue(raw as! AXValue, .cgPoint, &point) else { return nil }
        return point
    }

    private func sizeAttribute(_ element: AXUIElement, _ name: String) -> CGSize? {
        guard let raw = rawAttribute(element, name), CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        var size = CGSize.zero
        guard AXValueGetValue(raw as! AXValue, .cgSize, &size) else { return nil }
        return size
    }

    private func postCommandKey(virtualKey: CGKeyCode) -> Bool {
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false) else {
            return false
        }
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    private func waitForFinderTabChange() async {
        try? await Task.sleep(nanoseconds: tabChangeDelayNanoseconds)
    }
}

private struct FinderContext {
    var application: NSRunningApplication
    var element: AXUIElement
    var windows: [AXUIElement]
}
