import SwiftUI

struct SessionPickerView: View {
    let folderPath: String
    let onSelect: (_ sessionId: String?, _ label: String, _ session: SessionEntry?) -> Void

    private var folderLabel: String {
        URL(fileURLWithPath: folderPath).lastPathComponent
    }

    @State private var sessions: [SessionEntry] = []
    @State private var isLoading = true
    @State private var showingAll = false
    @State private var searchText = ""
    @FocusState private var isFocused: Bool

    private let previewCount = 5

    private var displayedSessions: [SessionEntry] {
        if showingAll {
            if searchText.isEmpty { return sessions }
            return sessions.filter {
                $0.display.localizedCaseInsensitiveContains(searchText) ||
                ($0.name?.localizedCaseInsensitiveContains(searchText) ?? false)
            }
        } else {
            return Array(sessions.prefix(previewCount))
        }
    }

    var body: some View {
        if showingAll {
            expandedView
        } else {
            startPageView
        }
    }

    // MARK: - Start Page (collapsed)

    private var startPageView: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer()
                    .frame(height: 40)

                newSessionButton

                if isLoading {
                    ProgressView()
                        .padding(.top, 32)
                } else if !sessions.isEmpty {
                    recentSessionsList

                    if sessions.count > previewCount {
                        showAllButton
                            .padding(.top, 12)
                    }
                }

                Spacer()
                    .frame(height: 40)
            }
            .frame(maxWidth: 600, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(.return) {
            onSelect(nil, folderLabel, nil)
            return .handled
        }
        .onAppear { isFocused = true }
        .task {
            let path = folderPath
            let loaded = await Task.detached {
                SessionLoader.loadSessions(for: path)
            }.value
            sessions = loaded
            isLoading = false
        }
    }

    private var newSessionButton: some View {
        Button {
            onSelect(nil, folderLabel, nil)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                Text("New Session")
                    .font(.title3)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(.tint.opacity(0.15))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 28)
    }

    private var recentSessionsList: some View {
        VStack(spacing: 0) {
            Text("Recent Sessions")
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

            ForEach(displayedSessions) { session in
                SessionRow(session: session, folderPath: folderPath)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        let label = session.name ?? String(session.display.prefix(30))
                        onSelect(session.id, label, session)
                    }

                if session.id != displayedSessions.last?.id {
                    Divider()
                        .padding(.horizontal, 16)
                }
            }
        }
    }

    private var showAllButton: some View {
        Button {
            showingAll = true
        } label: {
            HStack(spacing: 4) {
                Text("Show All Sessions (\(sessions.count))")
                Image(systemName: "chevron.down")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Expanded View (full list with search)

    private var expandedView: some View {
        VStack(spacing: 0) {
            HStack {
                Button {
                    showingAll = false
                    searchText = ""
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.up")
                        Text("Back")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    onSelect(nil, folderLabel, nil)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(.tint)
                        Text("New Session")
                            .fontWeight(.medium)
                    }
                }
                .buttonStyle(.plain)
            }
            .padding(10)

            Divider()

            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Search sessions...", text: $searchText)
                    .textFieldStyle(.plain)
            }
            .padding(10)

            Divider()

            if displayedSessions.isEmpty {
                Spacer()
                Text("No matching sessions")
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                List(displayedSessions) { session in
                    SessionRow(session: session, folderPath: folderPath)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            let label = session.name ?? String(session.display.prefix(30))
                            onSelect(session.id, label, session)
                        }
                }
                .listStyle(.plain)
            }
        }
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Session Row

private struct SessionRow: View {
    let session: SessionEntry
    let folderPath: String

    @State private var showingMessages = false
    @State private var loadedMessages: [String]?

    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f
    }()

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM/dd h:mm a"
        return f
    }()

    private var divider: some View {
        Text("|").foregroundStyle(.quaternary)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if let name = session.name {
                    Text(name)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }

                if let first = session.firstMessage {
                    Text(first)
                        .lineLimit(session.name != nil ? 1 : 2)
                } else if session.name == nil {
                    Text(session.display)
                        .lineLimit(2)
                }

                if let last = session.lastMessage, last != session.firstMessage {
                    Text(last)
                        .lineLimit(2)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 6) {
                    Text("\(Self.relativeFormatter.localizedString(for: session.timestamp, relativeTo: .now)) - \(Self.dateFormatter.string(from: session.timestamp))")
                        .foregroundStyle(.cyan)

                    if let pct = session.contextPercentLeft {
                        divider
                        Text("\(pct)% context left")
                            .foregroundStyle(pct > 60 ? .green : pct > 30 ? .yellow : .red)
                    }

                    if let branch = session.gitBranch {
                        divider
                        Label(branch, systemImage: "arrow.triangle.branch")
                            .foregroundStyle(.purple)
                    }
                }
                .font(.caption)
            }

            Button {
                if loadedMessages == nil {
                    let sid = session.id
                    let path = folderPath
                    Task.detached {
                        let msgs = SessionLoader.loadAllMessages(sessionId: sid, folderPath: path)
                        await MainActor.run {
                            loadedMessages = msgs
                            showingMessages = true
                        }
                    }
                } else {
                    showingMessages.toggle()
                }
            } label: {
                Image(systemName: "info.circle")
                    .foregroundStyle(.secondary)
                    .font(.caption)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showingMessages, arrowEdge: .trailing) {
                SessionMessagesPopover(messages: loadedMessages ?? [])
            }
        }
        .padding(.vertical, 2)
        .help(tooltipText)
    }

    private var tooltipText: String {
        var parts: [String] = []
        if let name = session.name {
            parts.append(name)
        }
        parts.append(session.id)
        parts.append("\(Self.relativeFormatter.localizedString(for: session.timestamp, relativeTo: .now)) - \(Self.dateFormatter.string(from: session.timestamp))")
        if let pct = session.contextPercentLeft {
            parts.append("\(pct)% context left")
        }
        if let branch = session.gitBranch {
            parts.append(branch)
        }
        if let last = session.lastMessage {
            parts.append("")
            parts.append("Last message:")
            parts.append(last)
        }
        return parts.joined(separator: "\n")
    }
}

// MARK: - Messages Popover

private struct SessionMessagesPopover: View {
    let messages: [String]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(messages.enumerated()), id: \.offset) { index, message in
                    Text(message)
                        .textSelection(.enabled)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)

                    if index < messages.count - 1 {
                        Divider()
                            .padding(.horizontal, 12)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .frame(idealWidth: 400, maxHeight: 500)
    }
}
