import SwiftUI

struct TabContainerView: View {
    @Bindable var windowState: WindowState
    @State private var tabPendingClose: TabInfo?
    @State private var loadingTabs: Set<UUID> = []
    @State private var composeExpanded = false
    @State private var terminalRefs: [UUID: TerminalRef] = [:]

    var body: some View {
        VStack(spacing: 0) {
            if windowState.tabs.count > 1 {
                tabBar
                Divider()
            }
            tabContent
        }
        .alert("Close Tab?", isPresented: Binding(
            get: { tabPendingClose != nil },
            set: { if !$0 { tabPendingClose = nil } }
        )) {
            Button("Close", role: .destructive) {
                if let tab = tabPendingClose {
                    windowState.closeTab(id: tab.id)
                }
                tabPendingClose = nil
            }
            Button("Cancel", role: .cancel) {
                tabPendingClose = nil
            }
        } message: {
            Text("This will end the terminal session in this tab.")
        }
        .focusedSceneValue(\.toggleCompose) {
            withAnimation(.easeInOut(duration: 0.2)) {
                composeExpanded.toggle()
            }
        }
        .onChange(of: composeExpanded) { oldValue, newValue in
            if oldValue && !newValue {
                focusSelectedTerminal()
            }
        }
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(windowState.tabs) { tab in
                tabButton(for: tab)
            }

            Button {
                windowState.addTab()
            } label: {
                Image(systemName: "plus")
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)

            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
    }

    private func tabButton(for tab: TabInfo) -> some View {
        HStack(spacing: 4) {
            Text(tab.label)
                .lineLimit(1)

            if windowState.tabs.count > 1 {
                Button {
                    if case .pickingSession = tab.phase {
                        windowState.closeTab(id: tab.id)
                    } else {
                        tabPendingClose = tab
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            windowState.selectedTabID == tab.id
                ? Color.accentColor.opacity(0.15)
                : Color.clear
        )
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture {
            windowState.selectedTabID = tab.id
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        if let folderURL = windowState.folderURL {
            ZStack {
                ForEach(windowState.tabs) { tab in
                    tabView(for: tab, folderURL: folderURL)
                        .id(tab.id)
                        .opacity(windowState.selectedTabID == tab.id ? 1 : 0)
                        .allowsHitTesting(windowState.selectedTabID == tab.id)
                }
            }
        }
    }

    private func focusSelectedTerminal() {
        guard let tabID = windowState.selectedTabID,
              let ref = terminalRefs[tabID] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            ref.focusTerminal()
        }
    }

    private func terminalRef(for tabID: UUID) -> TerminalRef {
        if let existing = terminalRefs[tabID] { return existing }
        let ref = TerminalRef()
        DispatchQueue.main.async { terminalRefs[tabID] = ref }
        return ref
    }

    @ViewBuilder
    private func tabView(for tab: TabInfo, folderURL: URL) -> some View {
        switch tab.phase {
        case .pickingSession:
            SessionPickerView(folderPath: folderURL.path) { sessionId in
                let label = sessionId != nil ? "Resumed Session" : "New Session"
                windowState.selectSession(tabID: tab.id, sessionId: sessionId, label: label)
            }
        case .running(let sessionId):
            let ref = terminalRef(for: tab.id)
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        TerminalSessionView(
                            folderURL: folderURL,
                            sessionId: sessionId,
                            onFirstOutput: {
                                loadingTabs.remove(tab.id)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    ref.focusTerminal()
                                }
                            },
                            terminalRef: ref
                        )
                        .onAppear { loadingTabs.insert(tab.id) }

                        if loadingTabs.contains(tab.id) {
                            Color.black
                            ProgressView("Launching session…")
                                .controlSize(.large)
                        }
                    }

                    if !composeExpanded {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                composeExpanded = true
                            }
                        } label: {
                            Image(systemName: "square.and.pencil")
                                .font(.body)
                                .frame(width: 32, height: 32)
                                .background(.ultraThinMaterial)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        .buttonStyle(.plain)
                        .padding(8)
                    }
                }

                if composeExpanded {
                    ComposeView(
                        onSubmit: { text in
                            ref.sendText(text)
                        },
                        isExpanded: $composeExpanded
                    )
                }
            }
        }
    }
}
