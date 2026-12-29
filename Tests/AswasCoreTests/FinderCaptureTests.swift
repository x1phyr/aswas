import Foundation
import Testing
@testable import AswasCore

struct FinderCaptureTests {
    private func entry(
        _ id: Int, _ title: String, at x: Double, path: String? = nil, view: String = "list"
    ) -> FinderCapturedWindowPayload {
        FinderCapturedWindowPayload(
            id: id, index: id, name: title, path: path ?? "/folders/\(title)",
            bounds: [x, 20, x + 800, 620], viewMode: view
        )
    }

    private func window(
        at x: Double, titles: [String], selected: Int = 0
    ) -> FinderAccessibilityWindowDescriptor {
        FinderAccessibilityWindowDescriptor(
            frame: CodableRect(x: x, y: 20, width: 800, height: 600),
            tabTitles: titles, selectedTabIndex: selected
        )
    }

    @Test
    func repeatedFoldersPreserveAllThirteenTabsAndSelection() throws {
        let entries = [
            entry(1, "A", at: 10), entry(2, "B", at: 200), entry(3, "C", at: 400),
            entry(4, "Copy", at: 10), entry(5, "Copy", at: 10, path: "/folders/Copy/"),
            entry(6, "Shared", at: 10), entry(7, "Shared", at: 200),
            entry(8, "D", at: 10), entry(9, "E", at: 200), entry(10, "F", at: 200),
            entry(11, "G", at: 400), entry(12, "H", at: 400), entry(13, "I", at: 400)
        ]
        let descriptors = [
            window(at: 10, titles: ["Copy", "A", "Shared", "D", "Copy"], selected: 1),
            window(at: 200, titles: ["E", "F", "B", "Shared"], selected: 2),
            window(at: 400, titles: ["C", "G", "I", "H"])
        ]
        let capture = FinderCapturedTabMatcher.match(windows: entries, descriptors: descriptors)
        let result = try FinderCapturePayloadMapper.map(
            FinderCapturePayload(schemaVersion: 1, windows: entries, warnings: []),
            tabCapture: capture
        )
        #expect(capture.snapshots.count == 3)
        #expect(result.state.windows.map(\.selectedTabIndex) == [1, 2, 0])
        #expect(result.state.windows.map { $0.tabs.map(\.displayName) } == descriptors.map(\.tabTitles))
        #expect(result.managedWindows.map(\.windowID).sorted() == Array(1...13))
        #expect(!result.warnings.contains { $0.code == .tabsUnavailable })
    }

    @Test
    func reservesOtherWindowsSelectedTabsBeforeMatchingInactiveCopies() {
        let entries = [
            entry(1, "A", at: 10), entry(2, "Shared", at: 200),
            entry(3, "Shared", at: 450, path: "/elsewhere/Shared")
        ]
        let first = window(at: 10, titles: ["A", "Shared"])
        let second = window(at: 200, titles: ["Shared"])
        for descriptors in [[first, second], [second, first]] {
            let snapshots = FinderCapturedTabMatcher.match(windows: entries, descriptors: descriptors).snapshots
            #expect(snapshots.map(\.windowIDs) == (descriptors.first == first ? [[1, 3], [2]] : [[2], [1, 3]]))
        }
    }

    @Test
    func matchesRepeatedSelectedFolderOnlyWithEquivalentWindowMetadata() {
        let descriptor = window(at: 10, titles: ["Shared", "A", "Shared"], selected: 2)
        let entries = [entry(1, "Shared", at: 10), entry(2, "A", at: 10)]
        let snapshots = FinderCapturedTabMatcher.match(
            windows: entries + [entry(3, "Shared", at: 10)], descriptors: [descriptor]
        ).snapshots
        #expect(snapshots.first?.selectedTabIndex == 2)
        #expect(snapshots.first?.tabs.map(\.path) == ["/folders/Shared", "/folders/A", "/folders/Shared"])
        for other in [entry(3, "Shared", at: 10, view: "icon"), entry(3, "Shared", at: 10, path: "/other/Shared")] {
            #expect(FinderCapturedTabMatcher.match(windows: entries + [other], descriptors: [descriptor]).snapshots.isEmpty)
        }
    }

    @Test
    func selectedFolderCanDisambiguateEqualTitlesAtTheSameFrame() {
        let entries = [
            entry(1, "Shared", at: 10), entry(2, "Shared", at: 10, path: "/other/Shared")
        ]
        var descriptor = window(at: 10, titles: ["Shared", "Shared"], selected: 1)
        for unverified in [nil, "/missing/Shared"] {
            descriptor.selectedFolderPath = unverified
            let capture = FinderCapturedTabMatcher.match(windows: entries, descriptors: [descriptor])
            #expect(capture.issue == .ambiguousTitle("Shared"))
            #expect(capture.snapshots.isEmpty)
        }
        descriptor.selectedFolderPath = "/folders/Shared/"
        let capture = FinderCapturedTabMatcher.match(windows: entries, descriptors: [descriptor])
        #expect(capture.issue == nil)
        #expect(capture.snapshots.first?.windowIDs == [2, 1])
        #expect(capture.snapshots.first?.selectedTabIndex == 1)
    }

    @Test
    func refusesToGuessOrderOfDistinctInactiveFoldersWithTheSameTitle() {
        let entries = [
            entry(1, "A", at: 10), entry(2, "Shared", at: 10),
            entry(3, "Shared", at: 400, path: "/elsewhere/Shared")
        ]
        let descriptor = window(at: 10, titles: ["Shared", "A", "Shared"], selected: 1)
        let capture = FinderCapturedTabMatcher.match(windows: entries, descriptors: [descriptor])
        #expect(capture.snapshots.isEmpty)
        #expect(capture.issue == .ambiguousTitle("Shared"))
    }

    @Test
    func resolvesStaleBoundsAfterMatchingAnotherWindowsInactiveTab() {
        let entries = [
            entry(1, "A", at: 10), entry(2, "B", at: 200),
            entry(3, "Shared", at: 400), entry(4, "Shared", at: 200, path: "/other/Shared")
        ]
        let descriptors = [
            window(at: 10, titles: ["A", "Shared"]),
            window(at: 200, titles: ["B", "Shared"])
        ]
        let capture = FinderCapturedTabMatcher.match(windows: entries, descriptors: descriptors)
        #expect(capture.snapshots.map(\.windowIDs) == [[1, 3], [2, 4]])
        #expect(capture.issue == nil)
    }

    @Test
    func cannotFlattenAnUnmatchedTabStripWithStaleBounds() throws {
        let entries = [
            entry(1, "A", at: 10), entry(2, "Shared", at: 200),
            entry(3, "Shared", at: 400, path: "/other/Shared")
        ]
        let capture = FinderCapturedTabMatcher.match(
            windows: entries, descriptors: [window(at: 10, titles: ["A", "Shared", "Shared"])]
        )
        let result = try FinderCapturePayloadMapper.map(
            FinderCapturePayload(schemaVersion: 1, windows: entries, warnings: []),
            tabCapture: capture
        )
        #expect(result.state.windows.count == 3)
        #expect(result.tabCaptureIssue == .ambiguousTitle("Shared"))
        #expect(result.warnings.contains { $0.code == .tabsUnavailable })
    }

    @Test
    func missingSelectionOrTitleCannotDefaultToTheFirstTab() {
        let entries = [entry(1, "A", at: 10), entry(2, "B", at: 10)]
        var unknownSelection = window(at: 10, titles: ["A", "B"])
        unknownSelection.selectedTabIndex = nil
        for descriptor in [unknownSelection, window(at: 10, titles: ["A", ""])] {
            let capture = FinderCapturedTabMatcher.match(windows: entries, descriptors: [descriptor])
            #expect(capture.snapshots.isEmpty)
            #expect(capture.issue == .incomplete)
        }
    }

    @Test
    func permissionIsRequiredOnlyForDetectedTabGroups() throws {
        let single = FinderCapturePayload(schemaVersion: 1, windows: [entry(1, "A", at: 10)], warnings: [])
        let denied = FinderTabCapture(issue: .accessibilityRequired)
        let result = try FinderCapturePayloadMapper.map(single, tabCapture: denied)
        #expect(result.tabCaptureIssue == nil)
        #expect(!result.warnings.contains { $0.code == .tabsUnavailable })

        var multi = single
        multi.windows.append(entry(2, "B", at: 10))
        let blocked = try FinderCapturePayloadMapper.map(multi, tabCapture: denied)
        #expect(blocked.tabCaptureIssue == .accessibilityRequired)
        #expect(blocked.warnings.contains { $0.code == .tabsUnavailable })
        let unreadable = try FinderCapturePayloadMapper.map(multi, tabCapture: FinderTabCapture())
        #expect(unreadable.tabCaptureIssue == .incomplete)
    }

    @Test
    func mapsWindowCaptureWithoutClaimingTabSupport() throws {
        let payload = FinderCapturePayload(
            schemaVersion: 1,
            windows: [
                FinderCapturedWindowPayload(
                    id: 42,
                    index: 1,
                    name: "项目 资源",
                    path: "/Users/test/项目 资源/",
                    bounds: [10, 20, 810, 620],
                    viewMode: "list"
                )
            ],
            warnings: []
        )

        let result = try FinderCapturePayloadMapper.map(payload)

        #expect(result.state.windows.count == 1)
        #expect(result.state.windows[0].frame == CodableRect(x: 10, y: 20, width: 800, height: 600))
        #expect(result.state.windows[0].tabs.map(\.path) == ["/Users/test/项目 资源"])
        #expect(result.state.windows[0].viewMode == .list)
        #expect(result.managedWindows == [FinderWindowReference(windowID: 42)])
        #expect(!result.warnings.contains { $0.code == .tabsUnavailable })
    }

    @Test
    func mapsAccessibilityTabSnapshotWithOrderAndSelection() throws {
        let payload = FinderCapturePayload(
            schemaVersion: 1,
            windows: [
                FinderCapturedWindowPayload(
                    id: 40,
                    index: 1,
                    name: "first",
                    path: "/Users/test/first",
                    bounds: [10, 20, 810, 620],
                    viewMode: "list"
                ),
                FinderCapturedWindowPayload(
                    id: 41,
                    index: 2,
                    name: "当前标签",
                    path: "/Users/test/current",
                    bounds: [10, 20, 810, 620],
                    viewMode: "list"
                ),
                FinderCapturedWindowPayload(
                    id: 42,
                    index: 3,
                    name: "last",
                    path: "/Users/test/last",
                    bounds: [10, 20, 810, 620],
                    viewMode: "list"
                )
            ],
            warnings: []
        )
        let snapshots = [
            FinderCapturedTabSnapshot(
                windowIDs: [40, 41, 42],
                tabs: [
                    FinderTabState(path: "/Users/test/first", displayName: "first"),
                    FinderTabState(path: "/Users/test/current", displayName: "current"),
                    FinderTabState(path: "/Users/test/last", displayName: "last")
                ],
                selectedTabIndex: 1
            )
        ]

        let result = try FinderCapturePayloadMapper.map(payload, tabCapture: FinderTabCapture(snapshots: snapshots))

        #expect(result.state.windows[0].tabs.map(\.path) == [
            "/Users/test/first",
            "/Users/test/current",
            "/Users/test/last"
        ])
        #expect(result.state.windows[0].selectedTabIndex == 1)
        #expect(result.managedWindows.map(\.windowID) == [40, 41, 42])
        #expect(!result.warnings.contains { $0.code == .tabsUnavailable })
    }

    @Test
    func matchesPhysicalWindowWhenInactiveTabsKeepStaleBounds() throws {
        let windows = [
            FinderCapturedWindowPayload(
                id: 10,
                index: 1,
                name: "task",
                path: "/workspace/task",
                bounds: [474, 79, 1765, 853],
                viewMode: "icon"
            ),
            FinderCapturedWindowPayload(
                id: 11,
                index: 4,
                name: "card",
                path: "/workspace/card",
                bounds: [33, 30, 1324, 804],
                viewMode: "icon"
            ),
            FinderCapturedWindowPayload(
                id: 12,
                index: 5,
                name: "card_pack",
                path: "/workspace/card/card_pack",
                bounds: [33, 30, 1324, 804],
                viewMode: "icon"
            )
        ]
        let descriptors = [
            FinderAccessibilityWindowDescriptor(
                frame: CodableRect(x: 474, y: 79, width: 1291, height: 774),
                tabTitles: ["card", "card_pack", "task"],
                selectedTabIndex: 2
            )
        ]

        let snapshots = FinderCapturedTabMatcher.match(
            windows: windows,
            descriptors: descriptors
        ).snapshots

        #expect(snapshots.count == 1)
        #expect(snapshots[0].windowIDs == [11, 12, 10])
        #expect(snapshots[0].tabs.map(\.path) == [
            "/workspace/card",
            "/workspace/card/card_pack",
            "/workspace/task"
        ])
        #expect(snapshots[0].selectedTabIndex == 2)
    }

    @Test
    func mapsStaleTabBoundsAsOnePhysicalWindowAtSelectedTabFrame() throws {
        let payload = FinderCapturePayload(
            schemaVersion: 1,
            windows: [
                FinderCapturedWindowPayload(
                    id: 10,
                    index: 1,
                    name: "task",
                    path: "/workspace/task",
                    bounds: [474, 79, 1765, 853],
                    viewMode: "icon"
                ),
                FinderCapturedWindowPayload(
                    id: 11,
                    index: 4,
                    name: "card",
                    path: "/workspace/card",
                    bounds: [33, 30, 1324, 804],
                    viewMode: "icon"
                ),
                FinderCapturedWindowPayload(
                    id: 12,
                    index: 5,
                    name: "card_pack",
                    path: "/workspace/card/card_pack",
                    bounds: [33, 30, 1324, 804],
                    viewMode: "icon"
                )
            ],
            warnings: []
        )
        let snapshot = FinderCapturedTabSnapshot(
            windowIDs: [11, 12, 10],
            tabs: [
                FinderTabState(path: "/workspace/card", displayName: "card"),
                FinderTabState(path: "/workspace/card/card_pack", displayName: "card_pack"),
                FinderTabState(path: "/workspace/task", displayName: "task")
            ],
            selectedTabIndex: 2
        )

        let result = try FinderCapturePayloadMapper.map(
            payload,
            tabCapture: FinderTabCapture(snapshots: [snapshot])
        )

        #expect(result.state.windows.count == 1)
        #expect(result.state.windows[0].tabs.map(\.path) == [
            "/workspace/card",
            "/workspace/card/card_pack",
            "/workspace/task"
        ])
        #expect(result.state.windows[0].selectedTabIndex == 2)
        #expect(result.state.windows[0].frame == CodableRect(
            x: 474,
            y: 79,
            width: 1291,
            height: 774
        ))
        #expect(!result.warnings.contains { $0.code == .tabsUnavailable })
    }

    @Test
    func accessibilitySnapshotsKeepSeparateWindowsWithIdenticalBounds() throws {
        let payload = FinderCapturePayload(
            schemaVersion: 1,
            windows: [
                FinderCapturedWindowPayload(
                    id: 1,
                    index: 1,
                    name: "First",
                    path: "/first",
                    bounds: [10, 20, 810, 620],
                    viewMode: "list"
                ),
                FinderCapturedWindowPayload(
                    id: 2,
                    index: 2,
                    name: "Second",
                    path: "/second",
                    bounds: [10, 20, 810, 620],
                    viewMode: "icon"
                )
            ],
            warnings: []
        )
        let snapshots = [
            FinderCapturedTabSnapshot(
                windowIDs: [1],
                tabs: [FinderTabState(path: "/first", displayName: "First")],
                selectedTabIndex: 0
            ),
            FinderCapturedTabSnapshot(
                windowIDs: [2],
                tabs: [FinderTabState(path: "/second", displayName: "Second")],
                selectedTabIndex: 0
            )
        ]

        let result = try FinderCapturePayloadMapper.map(payload, tabCapture: FinderTabCapture(snapshots: snapshots))

        #expect(result.state.windows.count == 2)
        #expect(result.state.windows.map { $0.tabs[0].path } == ["/first", "/second"])
        #expect(!result.warnings.contains { $0.code == .tabsUnavailable })
    }

    @Test
    func refusesAmbiguousDuplicateInactiveTabTitles() {
        let windows = [
            FinderCapturedWindowPayload(
                id: 1,
                index: 1,
                name: "Selected",
                path: "/selected",
                bounds: [400, 100, 1200, 700],
                viewMode: "list"
            ),
            FinderCapturedWindowPayload(
                id: 2,
                index: 2,
                name: "Duplicate",
                path: "/first-duplicate",
                bounds: [10, 10, 810, 610],
                viewMode: "list"
            ),
            FinderCapturedWindowPayload(
                id: 3,
                index: 3,
                name: "Duplicate",
                path: "/second-duplicate",
                bounds: [20, 20, 820, 620],
                viewMode: "list"
            )
        ]
        let descriptors = [
            FinderAccessibilityWindowDescriptor(
                frame: CodableRect(x: 400, y: 100, width: 800, height: 600),
                tabTitles: ["Duplicate", "Selected"],
                selectedTabIndex: 1
            )
        ]

        let snapshots = FinderCapturedTabMatcher.match(
            windows: windows,
            descriptors: descriptors
        ).snapshots

        #expect(snapshots.isEmpty)
    }

    @Test
    func groupsFinderTabWindowsBySharedBoundsWithoutAccessibility() throws {
        let payload = FinderCapturePayload(
            schemaVersion: 1,
            windows: [
                FinderCapturedWindowPayload(
                    id: 1,
                    index: 1,
                    name: "A",
                    path: "/a",
                    bounds: [34, 219, 1315, 1045],
                    viewMode: "list"
                ),
                FinderCapturedWindowPayload(
                    id: 2,
                    index: 4,
                    name: "B",
                    path: "/b",
                    bounds: [34, 219, 1315, 1045],
                    viewMode: "list"
                ),
                FinderCapturedWindowPayload(
                    id: 3,
                    index: 7,
                    name: "C",
                    path: "/c",
                    bounds: [34, 219, 1315, 1045],
                    viewMode: "list"
                ),
                FinderCapturedWindowPayload(
                    id: 4,
                    index: 2,
                    name: "Separate",
                    path: "/separate",
                    bounds: [33, 30, 1324, 804],
                    viewMode: "icon"
                )
            ],
            warnings: []
        )

        let result = try FinderCapturePayloadMapper.map(payload)

        #expect(result.state.windows.count == 2)
        #expect(result.state.windows[0].tabs.map(\.path) == ["/a", "/b", "/c"])
        #expect(result.state.windows[1].tabs.map(\.path) == ["/separate"])
        #expect(result.warnings.contains { $0.code == .tabsUnavailable })
        #expect(result.managedWindows.map(\.windowID) == [1, 2, 3, 4])
    }

    @Test
    func skipsInvalidWindowBoundsAndKeepsReadableWindows() throws {
        let payload = FinderCapturePayload(
            schemaVersion: 1,
            windows: [
                FinderCapturedWindowPayload(
                    id: 1,
                    index: 1,
                    name: "Broken",
                    path: "/broken",
                    bounds: [0, 0, 0, 0],
                    viewMode: "unknown"
                ),
                FinderCapturedWindowPayload(
                    id: 2,
                    index: 2,
                    name: "Good",
                    path: "/good",
                    bounds: [0, 0, 400, 300],
                    viewMode: "icon"
                )
            ],
            warnings: []
        )

        let result = try FinderCapturePayloadMapper.map(payload)

        #expect(result.state.windows.count == 1)
        #expect(result.managedWindows == [FinderWindowReference(windowID: 2)])
        #expect(result.warnings.contains { $0.code == .windowUnreadable })
    }
}

private actor CaptureIntegrationStub: FinderWorkspaceIntegration {
    let result: FinderCaptureResult

    init(result: FinderCaptureResult) {
        self.result = result
    }

    func checkCapabilities() async -> FinderCapabilities {
        FinderCapabilities(
            automationPermission: .granted,
            accessibilityPermission: .notRequired,
            canCaptureWindows: true,
            canRestoreWindows: true,
            canCaptureTabs: false,
            canRestoreTabs: false
        )
    }

    func requestAutomationPermission() async -> AutomationPermissionStatus { .granted }

    func captureCurrentState() async throws -> FinderCaptureResult { result }

    func restore(
        _ state: FinderWorkspaceState,
        mode: RestoreMode
    ) async throws -> FinderRestoreResult {
        FinderRestoreResult(
            restoredWindowCount: state.windows.count,
            restoredTabCount: state.tabCount
        )
    }

    func closeManagedWindows(
        _ windows: [FinderWindowReference]
    ) async throws -> FinderCloseResult {
        FinderCloseResult(closedWindowCount: windows.count)
    }
}

struct WorkspaceCaptureServiceTests {
    @Test
    func savesOnlyAfterSuccessfulCapture() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = JSONWorkspaceRepository(rootDirectory: directory)
        let state = makeWorkspace().finder
        let integration = CaptureIntegrationStub(
            result: FinderCaptureResult(
                state: state,
                managedWindows: [FinderWindowReference(windowID: 7)],
                warnings: []
            )
        )
        let service = WorkspaceCaptureService(
            integration: integration,
            repository: repository
        )

        let result = try await service.createWorkspace(named: "  RoyalMerge  ")

        #expect(result.workspace.name == "RoyalMerge")
        #expect(result.managedWindows == [FinderWindowReference(windowID: 7)])
        #expect(try await repository.list().map(\.id) == [result.workspace.id])
    }

    @Test
    func refusesToPersistAnUnreliableTabOrder() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = JSONWorkspaceRepository(rootDirectory: directory)
        let integration = CaptureIntegrationStub(
            result: FinderCaptureResult(
                state: makeWorkspace().finder,
                managedWindows: [FinderWindowReference(windowID: 7)],
                warnings: [
                    WorkspaceWarning(
                        code: .tabsUnavailable,
                        message: "Tab order was unavailable."
                    )
                ]
            )
        )
        let service = WorkspaceCaptureService(
            integration: integration,
            repository: repository
        )

        do {
            _ = try await service.createWorkspace(named: "Must Keep Tab Order")
            Issue.record("The save should have required reliable tab ordering.")
        } catch let error as FinderIntegrationError {
            #expect(error == .tabOrderUnavailable)
        }

        #expect(try await repository.list().isEmpty)
    }

    @Test
    func keepsExistingWorkspaceWhenUpdatedTabOrderIsUnreliable() async throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = JSONWorkspaceRepository(rootDirectory: directory)
        let existing = makeWorkspace(name: "Existing")
        try await repository.save(existing)
        let integration = CaptureIntegrationStub(
            result: FinderCaptureResult(
                state: FinderWorkspaceState(windows: []),
                managedWindows: [],
                warnings: [
                    WorkspaceWarning(
                        code: .tabsUnavailable,
                        message: "Tab order was unavailable."
                    )
                ]
            )
        )
        let service = WorkspaceCaptureService(
            integration: integration,
            repository: repository
        )

        do {
            _ = try await service.updateWorkspace(id: existing.id)
            Issue.record("The update should not overwrite a reliable workspace.")
        } catch let error as FinderIntegrationError {
            #expect(error == .tabOrderUnavailable)
        }

        #expect(try await repository.load(id: existing.id) == existing)
    }
}
