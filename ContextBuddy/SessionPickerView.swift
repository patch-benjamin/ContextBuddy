import SwiftUI

struct SessionPickerView: View {
    let folderPath: String
    let onSelect: (String?) -> Void

    @State private var sessions: [SessionEntry] = []
    @State private var isLoading = true
    @State private var searchText = ""

    private var filteredSessions: [SessionEntry] {
        if searchText.isEmpty { return sessions }
        return sessions.filter { $0.display.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            newSessionButton
            Divider()
            sessionList
        }
        .task {
            sessions = SessionLoader.loadSessions(for: folderPath)
            isLoading = false
        }
    }

    private var searchField: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search sessions...", text: $searchText)
                .textFieldStyle(.plain)
        }
        .padding(10)
    }

    private var newSessionButton: some View {
        Button {
            onSelect(nil)
        } label: {
            HStack {
                Image(systemName: "plus.circle.fill")
                    .foregroundStyle(.tint)
                Text("New Session")
                    .fontWeight(.medium)
                Spacer()
            }
            .padding(10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var sessionList: some View {
        if isLoading {
            Spacer()
            ProgressView()
            Spacer()
        } else if filteredSessions.isEmpty {
            Spacer()
            Text(sessions.isEmpty ? "No previous sessions" : "No matching sessions")
                .foregroundStyle(.secondary)
            Spacer()
        } else {
            List(filteredSessions) { session in
                SessionRow(session: session)
                    .contentShape(Rectangle())
                    .onTapGesture { onSelect(session.id) }
            }
            .listStyle(.plain)
        }
    }
}

private struct SessionRow: View {
    let session: SessionEntry

    private static let timeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.display)
                .lineLimit(2)

            HStack(spacing: 8) {
                Text(Self.timeFormatter.localizedString(for: session.timestamp, relativeTo: .now))
                    .foregroundStyle(.secondary)

                if let branch = session.gitBranch {
                    Label(branch, systemImage: "arrow.triangle.branch")
                        .foregroundStyle(.secondary)
                }

                if let pct = session.contextPercentLeft {
                    Text("\(pct)% context left")
                        .foregroundStyle(pct < 20 ? .red : .secondary)
                }
            }
            .font(.caption)
        }
        .padding(.vertical, 2)
    }
}
