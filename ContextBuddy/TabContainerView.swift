import SwiftUI
import TodoPanel
import UniformTypeIdentifiers

struct TabContainerView: View {
    @Bindable var windowState: WindowState
    @State private var tabPendingClose: TabInfo?
    @State private var loadingTabs: Set<UUID> = []
    @State private var composeExpandedTabs: Set<UUID> = []
    @State private var composeTexts: [UUID: String] = [:]
    @State private var terminalRefs: [UUID: TerminalRef] = [:]
    @State private var composeDragging = false
    @State private var activityMonitors: [UUID: SessionActivityMonitor] = [:]
    @State private var sessionMapStore: SessionMapStore?
    @State private var tabsWithUnreadCompletion: Set<UUID> = []
    @State private var musicOn = false
    @State private var speakLevel: SpeakLevel = .off

    private enum SpeakLevel {
        case off, low, high

        var next: SpeakLevel {
            switch self {
            case .off: return .low
            case .low: return .high
            case .high: return .off
            }
        }

        var icon: String {
            switch self {
            case .off: return "person.wave.2"
            case .low: return "waveform"
            case .high: return "waveform"
            }
        }
    }

    @State private var showTodoPanel = false
    @State private var todoPanelWidth: CGFloat = 300
    @GestureState private var todoPanelDragOffset: CGFloat = 0
    @State private var todoPanelDragging = false
    @State private var pendingPrompts: [UUID: String] = [:]
    @State private var audioToggling: Set<String> = []
    @State private var refreshingTabNames = false

    private var isComposeExpanded: Bool {
        guard let tabID = windowState.selectedTabID else { return false }
        return composeExpandedTabs.contains(tabID)
    }

    private func setComposeExpanded(_ expanded: Bool) {
        guard let tabID = windowState.selectedTabID else { return }
        if expanded {
            composeExpandedTabs.insert(tabID)
        } else {
            composeExpandedTabs.remove(tabID)
        }
    }

    private func isComposeExpanded(for tabID: UUID) -> Bool {
        composeExpandedTabs.contains(tabID)
    }

    var body: some View {
        VStack(spacing: 0) {
            if windowState.tabs.count > 1 {
                tabBar
                Divider()
            }
            HStack(spacing: 0) {
                tabContent
                    .frame(maxWidth: .infinity)

                if let folderURL = windowState.folderURL {
                    if showTodoPanel {
                        todoPanelDivider
                    }
                    TodoPanelView(
                        folderPath: folderURL.path,
                        isVisible: showTodoPanel,
                        onOpenTab: { prompt in
                            openTabWithPrompt(prompt)
                        }
                    )
                    .frame(width: showTodoPanel ? max(todoPanelWidth - todoPanelDragOffset, 200) : 0)
                    .clipped()
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .automatic) {
                Button {
                    toggleTodoPanel()
                } label: {
                    Image(systemName: showTodoPanel ? "checklist.checked" : "checklist")
                        .foregroundStyle(showTodoPanel ? Color.accentColor : .secondary)
                }
                .help("Toggle TODO Panel")
            }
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
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {
                tabPendingClose = nil
            }
        } message: {
            Text("This will end the terminal session in this tab.")
        }
        .focusedSceneValue(\.toggleCompose) {
            withAnimation(.easeInOut(duration: 0.2)) {
                toggleCompose()
            }
        }
        .focusedSceneValue(\.toggleTodoPanel) {
            toggleTodoPanel()
        }
        .focusedSceneValue(\.refreshTabNames) {
            refreshTabNames()
        }
        .focusedSceneValue(\.debugResize) {
            if let tabID = windowState.selectedTabID {
                terminalRefs[tabID]?.debugResize()
            }
        }
        .onAppear {
            if sessionMapStore == nil, let folder = windowState.folderURL {
                let store = SessionMapStore(folderPath: folder.path)
                sessionMapStore = store
                // Refresh and apply names for restored tabs
                for i in windowState.tabs.indices {
                    if case .running(let sessionId) = windowState.tabs[i].phase,
                       let sessionId {
                        store.refreshSession(sessionId: sessionId, folderPath: folder.path)
                        if let name = store.entry(for: sessionId)?.name {
                            windowState.tabs[i].label = name
                        }
                    }
                }
            }
        }
        .onChange(of: windowState.selectedTabID) { _, newID in
            if let newID {
                tabsWithUnreadCompletion.remove(newID)
                refreshSessionForTab(tabID: newID)
            }
            focusActiveInput()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard let window = notification.object as? NSWindow,
                  let tabID = windowState.selectedTabID,
                  let ref = terminalRefs[tabID],
                  ref.terminalView?.window === window else { return }
            focusActiveInput()
            refreshAudioStatus()
            if let folder = windowState.folderURL {
                sessionMapStore?.refreshAllSessions(folderPath: folder.path)
            }
        }
    }

    private func toggleTodoPanel() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showTodoPanel.toggle()
        }
    }

    private func refreshTabNames() {
        guard !refreshingTabNames, let folder = windowState.folderURL else { return }
        refreshingTabNames = true
        // Refresh each tab's session (ensures sessions not yet in store are included)
        for tab in windowState.tabs {
            if let sid = sessionIdForTab(tab) {
                sessionMapStore?.refreshSession(sessionId: sid, folderPath: folder.path)
            }
        }
        // Apply updated names to tabs
        for i in windowState.tabs.indices {
            if let sid = sessionIdForTab(windowState.tabs[i]),
               let name = sessionMapStore?.sessions[sid]?.name {
                windowState.tabs[i].label = name
            }
        }
        windowState.changeVersion += 1
        // Brief spinner so the user sees feedback
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            refreshingTabNames = false
        }
    }

    private func openTabWithPrompt(_ prompt: String) {
        windowState.addTab()
        guard let newTabID = windowState.selectedTabID else { return }
        windowState.selectSession(tabID: newTabID, sessionId: nil, label: "TODO Task")
        pendingPrompts[newTabID] = prompt
    }

    private func toggleCompose() {
        guard let tabID = windowState.selectedTabID else { return }
        let wasExpanded = composeExpandedTabs.contains(tabID)
        if wasExpanded {
            // Inject compose text back into terminal, then clear it
            let text = composeTexts[tabID] ?? ""
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let ref = terminalRefs[tabID] {
                ref.pasteText(text)
            }
            composeTexts[tabID] = ""
            composeExpandedTabs.remove(tabID)
            focusActiveInput()
        } else {
            // If no compose text preserved, grab in-progress text from terminal
            let existing = composeTexts[tabID] ?? ""
            if existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let ref = terminalRefs[tabID], let grabbed = ref.grabInputText() {
                composeTexts[tabID] = grabbed
            }
            composeExpandedTabs.insert(tabID)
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

            speakCycleButton

            audioToggleButton(
                icon: musicOn ? "music.note" : "music.note.slash",
                isOn: musicOn,
                loading: audioToggling.contains("music"),
                help: musicOn ? "Music on" : "Music off"
            ) {
                toggleAudio(type: "music")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
        .onAppear { refreshAudioStatus() }
    }

    private var speakCycleButton: some View {
        let loading = audioToggling.contains("speak") || audioToggling.contains("speak-waiting")
        let isOn = speakLevel != .off
        let helpText: String = switch speakLevel {
        case .off: "Audio off"
        case .low: "Audio low"
        case .high: "Audio high"
        }
        return Button {
            cycleSpeakLevel()
        } label: {
            ZStack {
                Image(systemName: speakLevel.icon)
                    .opacity(loading ? 0 : 1)
                if loading {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(width: 28, height: 28)
            .foregroundStyle(isOn ? .primary : .tertiary)
            .overlay(alignment: .topTrailing) {
                if isOn && !loading {
                    Circle()
                        .fill(speakLevel == .high ? .red : .orange)
                        .frame(width: 6, height: 6)
                        .offset(x: 2, y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .help(helpText)
    }

    private func audioToggleButton(icon: String, isOn: Bool, loading: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Image(systemName: icon)
                    .opacity(loading ? 0 : 1)
                if loading {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .frame(width: 28, height: 28)
            .foregroundStyle(isOn ? .primary : .tertiary)
            .overlay(alignment: .topTrailing) {
                if isOn && !loading {
                    Circle()
                        .fill(.red)
                        .frame(width: 6, height: 6)
                        .offset(x: 2, y: 4)
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(loading)
        .help(help)
    }

    private var todoPanelDivider: some View {
        Rectangle()
            .fill(Color.clear)
            .frame(width: 12)
            .contentShape(Rectangle())
            .overlay(Divider(), alignment: .center)
            .onHover { hovering in
                if hovering {
                    NSCursor.resizeLeftRight.push()
                } else {
                    NSCursor.pop()
                }
            }
            .gesture(
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .updating($todoPanelDragOffset) { value, state, _ in
                        state = value.translation.width
                    }
                    .onChanged { _ in
                        if !todoPanelDragging { todoPanelDragging = true }
                    }
                    .onEnded { value in
                        let newWidth = todoPanelWidth - value.translation.width
                        todoPanelWidth = max(newWidth, 200)
                        todoPanelDragging = false
                    }
            )
    }

    private func cycleSpeakLevel() {
        let script = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/hooks/toggle-audio.sh").path

        switch speakLevel {
        case .off:
            // off → low: enable speak-waiting
            audioToggling.insert("speak-waiting")
            Self.runScriptAsync(script, arguments: ["speak-waiting", "on"]) { output in
                parseAudioOutput(output)
                audioToggling.remove("speak-waiting")
            }
        case .low:
            // low → high: disable speak-waiting, enable speak
            audioToggling.insert("speak")
            audioToggling.insert("speak-waiting")
            Self.runScriptAsync(script, arguments: ["speak-waiting", "off"]) { _ in
                Self.runScriptAsync(script, arguments: ["speak", "on"]) { output in
                    self.parseAudioOutput(output)
                    self.audioToggling.remove("speak")
                    self.audioToggling.remove("speak-waiting")
                }
            }
        case .high:
            // high → off: disable speak
            audioToggling.insert("speak")
            Self.runScriptAsync(script, arguments: ["speak", "off"]) { output in
                parseAudioOutput(output)
                audioToggling.remove("speak")
            }
        }
    }

    private func toggleAudio(type: String) {
        audioToggling.insert(type)
        let script = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/hooks/toggle-audio.sh").path
        Self.runScriptAsync(script, arguments: [type, "toggle"]) { output in
            parseAudioOutput(output)
            audioToggling.remove(type)
        }
    }

    private func refreshAudioStatus() {
        let script = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/hooks/toggle-audio.sh").path
        Self.runScriptAsync(script, arguments: ["all", "status"]) { output in
            parseAudioOutput(output)
        }
    }

    private func parseAudioOutput(_ output: String) {
        var speakOn = speakLevel == .high
        var speakLowOn = speakLevel == .low
        if output.contains("Speak: on") { speakOn = true }
        else if output.contains("Speak: off") { speakOn = false }
        if output.contains("Speak-waiting: on") { speakLowOn = true }
        else if output.contains("Speak-waiting: off") { speakLowOn = false }
        if speakOn { speakLevel = .high }
        else if speakLowOn { speakLevel = .low }
        else { speakLevel = .off }
        if output.contains("Music: on") { musicOn = true }
        else if output.contains("Music: off") { musicOn = false }
    }

    private static func runScriptAsync(_ path: String, arguments: [String], completion: @escaping @MainActor (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = [path] + arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
            } catch {
                DispatchQueue.main.async { completion("") }
                return
            }
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            DispatchQueue.main.async { completion(output) }
        }
    }

    private func tabButton(for tab: TabInfo) -> some View {
        let monitor = activityMonitors[tab.id]
        let sid = sessionIdForTab(tab)
        let worktree = sid.flatMap { sessionMapStore?.entry(for: $0)?.worktree }

        return TabButtonView(
            tab: tab,
            monitor: monitor,
            isSelected: windowState.selectedTabID == tab.id,
            hasUnread: tabsWithUnreadCompletion.contains(tab.id),
            showClose: windowState.tabs.count > 1,
            isRefreshing: refreshingTabNames,
            onSelect: { windowState.selectedTabID = tab.id },
            onClose: {
                if case .pickingSession = tab.phase {
                    windowState.closeTab(id: tab.id)
                } else {
                    tabPendingClose = tab
                }
            },
            onUnread: { tabsWithUnreadCompletion.insert(tab.id) },
            onBecameIdle: {
                refreshSessionForTab(tabID: tab.id)
                if windowState.selectedTabID == tab.id {
                    terminalRefs[tab.id]?.nudgeResize()
                }
            },
            isBackground: windowState.selectedTabID != tab.id,
            worktreePath: worktree,
            tooltip: tabTooltip(for: tab)
        )
        .onChange(of: monitor?.resolvedSessionId) { _, newId in
            if let newId {
                windowState.updateSessionId(tabID: tab.id, sessionId: newId)
                if let folder = windowState.folderURL {
                    sessionMapStore?.refreshSession(sessionId: newId, folderPath: folder.path)
                }
            }
        }
        .onChange(of: sessionIdForTab(tab).flatMap { sessionMapStore?.sessions[$0]?.name }) { _, newName in
            if let newName, let index = windowState.tabs.firstIndex(where: { $0.id == tab.id }) {
                windowState.tabs[index].label = newName
                windowState.changeVersion += 1
            }
        }
    }

    private func tabTooltip(for tab: TabInfo) -> String {
        guard let entry = tab.sessionEntry else {
            if case .pickingSession = tab.phase { return "Picking session…" }
            return "New session"
        }
        var parts: [String] = [entry.display]
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        parts.append(formatter.localizedString(for: entry.timestamp, relativeTo: .now))
        if let pct = entry.contextPercentLeft {
            parts.append("\(pct)% context left")
        }
        if let branch = entry.gitBranch {
            parts.append(branch)
        }
        if let sid = sessionIdForTab(tab),
           let worktree = sessionMapStore?.entry(for: sid)?.worktree {
            parts.append("Worktree: \(worktree)")
        }
        if let last = entry.lastMessage {
            parts.append("")
            parts.append("Last message:")
            parts.append(last)
        }
        return parts.joined(separator: "\n")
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

    private func focusActiveInput() {
        guard let tabID = windowState.selectedTabID,
              let ref = terminalRefs[tabID] else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            if composeExpandedTabs.contains(tabID) {
                if let window = ref.terminalView?.window {
                    focusComposeField(in: window)
                }
            } else {
                ref.focusTerminal()
            }
        }
    }

    private func focusComposeField(in window: NSWindow) {
        func findTextView(in view: NSView) -> SubmittableTextView? {
            if let textView = view as? SubmittableTextView { return textView }
            for subview in view.subviews {
                if let found = findTextView(in: subview) { return found }
            }
            return nil
        }
        if let contentView = window.contentView,
           let textView = findTextView(in: contentView) {
            window.makeFirstResponder(textView)
        }
    }

    private func startActivityMonitor(for tabID: UUID, sessionId: String?, folderPath: String) {
        guard activityMonitors[tabID] == nil else { return }
        let monitor = SessionActivityMonitor(sessionId: sessionId, folderPath: folderPath)
        activityMonitors[tabID] = monitor
        monitor.start()
    }

    private func stopActivityMonitor(for tabID: UUID) {
        activityMonitors[tabID]?.stop()
        activityMonitors.removeValue(forKey: tabID)
    }

    private func sessionIdForTab(_ tab: TabInfo) -> String? {
        if case .running(let sessionId) = tab.phase {
            return sessionId ?? activityMonitors[tab.id]?.resolvedSessionId
        }
        return nil
    }

    private func refreshSessionForTab(tabID: UUID) {
        guard let folder = windowState.folderURL,
              let tab = windowState.tabs.first(where: { $0.id == tabID }),
              let sid = sessionIdForTab(tab) else { return }
        sessionMapStore?.refreshSession(sessionId: sid, folderPath: folder.path)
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
            SessionPickerView(folderPath: folderURL.path) { sessionId, label, session in
                windowState.selectSession(tabID: tab.id, sessionId: sessionId, label: label, session: session)
            }
        case .running(let sessionId):
            let ref = terminalRef(for: tab.id)
            let expanded = isComposeExpanded(for: tab.id)
            VStack(spacing: 0) {
                ZStack(alignment: .bottomTrailing) {
                    ZStack {
                        TerminalSessionView(
                            folderURL: folderURL,
                            sessionId: sessionId,
                            worktreePath: sessionId.flatMap { sessionMapStore?.entry(for: $0)?.worktree },
                            onFirstOutput: {
                                loadingTabs.remove(tab.id)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                    ref.focusTerminal()
                                }
                                // Inject pending prompt if any
                                if let prompt = pendingPrompts[tab.id] {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                        ref.pasteText("\(prompt)\r")
                                        pendingPrompts.removeValue(forKey: tab.id)
                                    }
                                }
                            },
                            terminalRef: ref
                        )
                        .onAppear {
                            loadingTabs.insert(tab.id)
                            startActivityMonitor(for: tab.id, sessionId: sessionId, folderPath: folderURL.path)
                        }
                        .onDisappear {
                            stopActivityMonitor(for: tab.id)
                        }

                        if loadingTabs.contains(tab.id) {
                            Color.black
                            ProgressView("Launching session…")
                                .controlSize(.large)
                        }

                        if composeDragging || todoPanelDragging {
                            Color(nsColor: .windowBackgroundColor)
                        }
                    }

                    if !expanded {
                        Button {
                            // Grab in-progress text from terminal before opening compose
                            if let grabbed = ref.grabInputText() {
                                composeTexts[tab.id] = grabbed
                            }
                            withAnimation(.easeInOut(duration: 0.2)) {
                                _ = composeExpandedTabs.insert(tab.id)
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
                .onDrop(of: [.fileURL], isTargeted: nil) { providers in
                    guard let provider = providers.first else { return false }
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        guard let url else { return }
                        let path = url.path
                        DispatchQueue.main.async {
                            if expanded {
                                let current = composeTexts[tab.id] ?? ""
                                composeTexts[tab.id] = current.isEmpty ? path : current + " " + path
                            } else {
                                ref.pasteText(path)
                            }
                        }
                    }
                    return true
                }

                if expanded {
                    ComposeView(
                        onSubmit: { text in
                            ref.sendText(text)
                        },
                        onDismiss: { text in
                            ref.pasteText(text)
                        },
                        isExpanded: Binding(
                            get: { composeExpandedTabs.contains(tab.id) },
                            set: { newValue in
                                if newValue {
                                    composeExpandedTabs.insert(tab.id)
                                } else {
                                    composeExpandedTabs.remove(tab.id)
                                    focusActiveInput()
                                }
                            }
                        ),
                        text: Binding(
                            get: { composeTexts[tab.id] ?? "" },
                            set: { composeTexts[tab.id] = $0 }
                        ),
                        isDragging: $composeDragging
                    )
                }
            }
        }
    }
}

/// Separate view to ensure proper @Observable tracking for activity monitors.
/// When `monitor.isActive` changes, this view re-renders independently.
private struct TabButtonView: View {
    let tab: TabInfo
    var monitor: SessionActivityMonitor?
    let isSelected: Bool
    let hasUnread: Bool
    let showClose: Bool
    let isRefreshing: Bool
    let onSelect: () -> Void
    let onClose: () -> Void
    let onUnread: () -> Void
    let onBecameIdle: () -> Void
    let isBackground: Bool
    let worktreePath: String?
    let tooltip: String

    var body: some View {
        HStack(spacing: 4) {
            if isRefreshing || monitor?.isActive == true {
                ProgressView()
                    .controlSize(.small)
            } else if hasUnread {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 6, height: 6)
            }

            if let worktreePath {
                Image(systemName: "arrow.triangle.branch")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help("Worktree: \(worktreePath)")
            }

            Text(tab.label)
                .lineLimit(1)

            if showClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(isSelected ? Color.accentColor.opacity(0.15) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .help(tooltip)
        .onChange(of: monitor?.isActive) { wasActive, nowActive in
            if wasActive == true && nowActive != true {
                onBecameIdle()
                if isBackground {
                    onUnread()
                }
            }
        }
    }
}
