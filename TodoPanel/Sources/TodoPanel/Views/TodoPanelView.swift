import SwiftUI

public struct TodoPanelView: View {
    private let folderPath: String
    private let isVisible: Bool
    private let onOpenTab: (String) -> Void

    @State private var store: TodoFileStore?
    @State private var noTicketFound = false
    @State private var skillChecker: SkillInstallChecker?

    public init(folderPath: String, isVisible: Bool = true, onOpenTab: @escaping (String) -> Void) {
        self.folderPath = folderPath
        self.isVisible = isVisible
        self.onOpenTab = onOpenTab
    }

    public var body: some View {
        Group {
            if let store {
                panelContent(store: store)
            } else if noTicketFound {
                emptyState
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minWidth: 200)
        .task {
            initializeStore()
            checkSkills()
        }
        .onChange(of: isVisible) { _, visible in
            if visible {
                checkSkills()
            }
        }
    }

    @ViewBuilder
    private func panelContent(store: TodoFileStore) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Skill install/update banner
                if let checker = skillChecker, checker.shouldShowBanner {
                    SkillBannerView(checker: checker)
                }

                // Ticket header (collapsible with context.md)
                TicketHeaderView(
                    ticketID: store.state.ticketID,
                    contextContent: store.state.contextContent,
                    availableTickets: store.availableTickets,
                    onSwitchTicket: { store.switchTicket($0) }
                )

                // TODO list
                TodoListView(
                    store: store,
                    ticketDir: "\(folderPath)/.claude/tickets/\(store.state.ticketID)",
                    onOpenTab: onOpenTab
                )

                // Files
                TicketFilesView(files: store.state.files)
            }
            .padding(.vertical, 8)
        }
    }

    private var emptyState: some View {
        VStack(spacing: 0) {
            if let checker = skillChecker, checker.shouldShowBanner {
                SkillBannerView(checker: checker)
                    .padding(.bottom, 8)
            }

            Spacer()

            VStack(spacing: 8) {
                Image(systemName: "checklist")
                    .font(.system(size: 24))
                    .foregroundStyle(.secondary)
                Text("No ticket found")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Text("Run /todo in a Claude session to initialize")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func checkSkills() {
        let checker = SkillInstallChecker(folderPath: folderPath)
        checker.check()
        skillChecker = checker
    }

    private func initializeStore() {
        // Try to detect ticket from git branch
        if let ticketID = TicketDetector.detect(in: folderPath),
           TicketDetector.ticketFolderExists(in: folderPath, ticketID: ticketID) {
            let s = TodoFileStore(folderPath: folderPath, ticketID: ticketID)
            s.startPolling()
            store = s
            return
        }

        // Try to find any ticket folder (most recently modified)
        let ticketsDir = "\(folderPath)/.claude/tickets"
        if let dirs = try? FileManager.default.contentsOfDirectory(atPath: ticketsDir) {
            let sorted = dirs.compactMap { dir -> (String, Date)? in
                let path = "\(ticketsDir)/\(dir)"
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else { return nil }
                let date = (try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date ?? .distantPast
                return (dir, date)
            }.sorted { $0.1 > $1.1 }

            if let first = sorted.first {
                let s = TodoFileStore(folderPath: folderPath, ticketID: first.0)
                s.startPolling()
                store = s
                return
            }
        }

        noTicketFound = true
    }
}
