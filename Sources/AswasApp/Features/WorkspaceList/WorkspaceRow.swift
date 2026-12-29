import AswasCore
import SwiftUI

struct WorkspaceRow: View {
    let workspace: WorkspaceSnapshot

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(workspace.name)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(L10n.summary(workspace.finder))
                        .layoutPriority(1)
                    Spacer(minLength: 0)
                    WorkspaceSavedTimeText(date: workspace.updatedAt, compact: true)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
            .padding(.vertical, 5)
        } icon: {
            Image(systemName: "macwindow.on.rectangle")
        }
        .help(workspace.name)
    }
}

struct WorkspaceSavedTimeText: View {
    let date: Date
    var compact = false
    @Environment(\.locale) private var locale

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            Text(label(relativeTo: context.date))
        }
        .help(date.formatted(.dateTime.year().month(.wide).day().hour().minute().locale(locale)))
    }

    private func label(relativeTo now: Date) -> String {
        guard abs(date.timeIntervalSince(now)) >= 60 else {
            return L10n.text(compact ? "workspace.just_now" : "workspace.saved_just_now")
        }
        let style = Date.RelativeFormatStyle(
            presentation: .numeric,
            unitsStyle: compact ? .abbreviated : .wide,
            locale: locale
        )
        let relative = date.formatted(style)
        return compact ? relative : L10n.text("workspace.saved_at", relative)
    }
}
