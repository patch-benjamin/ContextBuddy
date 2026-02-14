import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FolderSelectionView: View {
    var windowState: WindowState
    var recentFoldersStore: RecentFoldersStore
    @State private var allSessionFolders: [URL] = []

    private var suggestedFolders: [URL] {
        let recentPaths = Set(recentFoldersStore.recentFolders.map(\.path))
        return allSessionFolders.filter { !recentPaths.contains($0.path) }
    }

    var body: some View {
        ScrollView {
        VStack(spacing: 24) {
            Spacer()
                .frame(height: 20)

            Image(systemName: "folder.badge.plus")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)

            Text("Open a folder to get started")
                .font(.title2)
                .foregroundStyle(.secondary)

            Button("Open Folder...") {
                openFolderPanel()
            }
            .controlSize(.large)

            if !recentFoldersStore.recentFolders.isEmpty {
                Divider()
                    .frame(maxWidth: 300)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Recent Folders")
                        .font(.headline)
                        .padding(.bottom, 4)

                    List {
                        ForEach(recentFoldersStore.recentFolders, id: \.path) { url in
                            Button {
                                selectFolder(url)
                            } label: {
                                HStack {
                                    Image(systemName: "folder")
                                    Text(url.lastPathComponent)
                                    Spacer()
                                    Text(url.deletingLastPathComponent().path)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                let url = recentFoldersStore.recentFolders[index]
                                recentFoldersStore.removeFolder(url)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .frame(height: CGFloat(min(recentFoldersStore.recentFolders.count, 10)) * 28)
                }
                .frame(maxWidth: 400)
            }

            if !suggestedFolders.isEmpty {
                Divider()
                    .frame(maxWidth: 300)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Claude Sessions Found")
                        .font(.headline)
                        .padding(.bottom, 4)

                    List {
                        ForEach(suggestedFolders, id: \.path) { url in
                            Button {
                                selectFolder(url)
                            } label: {
                                HStack {
                                    Image(systemName: "bubble.left")
                                    Text(url.lastPathComponent)
                                    Spacer()
                                    Text(url.deletingLastPathComponent().path)
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listStyle(.plain)
                    .frame(height: CGFloat(min(suggestedFolders.count, 10)) * 28)
                }
                .frame(maxWidth: 400)
            }

            Spacer()
                .frame(height: 20)
        }
        .frame(maxWidth: .infinity)
        .padding()
        }
        .task {
            allSessionFolders = loadAllSessionFolders()
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            guard let provider = providers.first else { return false }
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.hasDirectoryPath else { return }
                DispatchQueue.main.async {
                    selectFolder(url)
                }
            }
            return true
        }
    }

    private func openFolderPanel() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.message = "Select a folder for this window"
        panel.prompt = "Open"

        guard panel.runModal() == .OK, let url = panel.url else { return }
        selectFolder(url)
    }

    private func selectFolder(_ url: URL) {
        recentFoldersStore.addFolder(url)
        windowState.selectFolder(url)
    }

    private func loadAllSessionFolders() -> [URL] {
        let historyFile = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/history.jsonl")
        guard let data = try? Data(contentsOf: historyFile),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }

        var seen = Set<String>()
        var folders: [URL] = []

        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let project = json["project"] as? String,
                  !seen.contains(project),
                  FileManager.default.fileExists(atPath: project) else {
                continue
            }
            seen.insert(project)
            folders.append(URL(fileURLWithPath: project))
        }

        return folders
    }
}

