import Foundation
import Testing
@testable import AswasCore

struct AswasURLCommandTests {
    private let id = UUID(uuidString: "6F1C2B9E-2D4A-4B7C-9E10-3A5D7F8B1C22")!

    @Test
    func parsesEveryDocumentedForm() {
        #expect(AswasURLCommand(url: URL(string: "aswas://open")!) == .open)
        #expect(AswasURLCommand(url: URL(string: "aswas://restore-last")!) == .restoreLast)
        #expect(
            AswasURLCommand(url: URL(string: "aswas://restore?id=6F1C2B9E-2D4A-4B7C-9E10-3A5D7F8B1C22")!)
                == .restore(id)
        )
        #expect(
            AswasURLCommand(url: URL(string: "aswas://restore?name=Client%20Review")!)
                == .restoreNamed("Client Review")
        )
    }

    @Test
    func everyCommandSurvivesTheTripThroughItsURL() {
        let commands: [AswasURLCommand] = [
            .open, .restore(id), .restoreNamed("Q3 & Q4 / Drafts"), .restoreLast
        ]
        for command in commands {
            #expect(AswasURLCommand(url: command.url) == command)
        }
    }

    @Test
    func rejectsForeignSchemesUnknownVerbsAndEmptyTargets() {
        let rejected = [
            "https://open",
            "aswas://close-all",
            "aswas://restore",
            "aswas://restore?id=not-a-uuid",
            "aswas://restore?name=%20%20"
        ]
        for string in rejected {
            #expect(AswasURLCommand(url: URL(string: string)!) == nil)
        }
    }

    @Test
    func findsTheMeantWorkspace() {
        let older = makeWorkspace(name: "Client Review", updatedAt: Date(timeIntervalSince1970: 1_000))
        let newer = makeWorkspace(name: "Weekly Planning", updatedAt: Date(timeIntervalSince1970: 2_000))
        let workspaces = [newer, older]

        #expect(AswasURLCommand.restore(older.id).target(in: workspaces) == older)
        #expect(AswasURLCommand.restoreNamed("client review").target(in: workspaces) == older)
        #expect(AswasURLCommand.restoreLast.target(in: workspaces) == newer)
        #expect(AswasURLCommand.restore(UUID()).target(in: workspaces) == nil)
        #expect(AswasURLCommand.restoreNamed("Missing").target(in: workspaces) == nil)
        #expect(AswasURLCommand.restoreLast.target(in: []) == nil)
    }

    @Test
    func refusesANameThatSeveralWorkspacesShare() {
        let workspaces = [
            makeWorkspace(name: "Drafts"),
            makeWorkspace(name: "drafts")
        ]
        #expect(AswasURLCommand.restoreNamed("Drafts").target(in: workspaces) == nil)
    }
}
