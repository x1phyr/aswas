import Foundation

/// A command another app can send to aswas as a URL, for example from Shortcuts,
/// a launcher such as Raycast or Alfred, or a script with `open`:
///
/// - `aswas://open` shows the aswas window.
/// - `aswas://restore?id=<workspace UUID>` restores that workspace.
/// - `aswas://restore?name=<workspace name>` restores the one workspace with that name.
/// - `aswas://restore-last` restores the most recently updated workspace.
///
/// Restores use the default restore mode from Settings, so Replace still shows its
/// preview and waits for confirmation.
public enum AswasURLCommand: Equatable, Sendable {
    case open
    case restore(UUID)
    case restoreNamed(String)
    case restoreLast

    public static let scheme = "aswas"

    private enum Verb: String {
        case open
        case restore
        case restoreLast = "restore-last"
    }

    public init?(url: URL) {
        guard url.scheme?.lowercased() == Self.scheme,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let verb = components.host.flatMap({ Verb(rawValue: $0.lowercased()) })
        else { return nil }

        func value(_ name: String) -> String? {
            components.queryItems?.first { $0.name == name }?.value
        }

        switch verb {
        case .open:
            self = .open
        case .restoreLast:
            self = .restoreLast
        case .restore:
            if let id = value("id").flatMap(UUID.init(uuidString:)) {
                self = .restore(id)
            } else if let name = value("name")?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !name.isEmpty {
                self = .restoreNamed(name)
            } else {
                return nil
            }
        }
    }

    public var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case .open:
            components.host = Verb.open.rawValue
        case .restore(let id):
            components.host = Verb.restore.rawValue
            components.queryItems = [URLQueryItem(name: "id", value: id.uuidString)]
        case .restoreNamed(let name):
            components.host = Verb.restore.rawValue
            components.queryItems = [URLQueryItem(name: "name", value: name)]
        case .restoreLast:
            components.host = Verb.restoreLast.rawValue
        }
        // Scheme and host are fixed ASCII; URLComponents percent-encodes the query.
        return components.url!
    }

    /// The command's kind for the log, never a workspace name or ID.
    public var logName: String {
        switch self {
        case .open: "open"
        case .restore: "restore-id"
        case .restoreNamed: "restore-name"
        case .restoreLast: "restore-last"
        }
    }

    /// The workspace a restore command means, or `nil` when none or several match.
    /// `workspaces` is expected newest first, as the library lists them.
    public func target(in workspaces: [WorkspaceSnapshot]) -> WorkspaceSnapshot? {
        switch self {
        case .open:
            return nil
        case .restore(let id):
            return workspaces.first { $0.id == id }
        case .restoreNamed(let name):
            let matches = workspaces.filter {
                $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
            }
            return matches.count == 1 ? matches[0] : nil
        case .restoreLast:
            return workspaces.max { $0.updatedAt < $1.updatedAt }
        }
    }
}
