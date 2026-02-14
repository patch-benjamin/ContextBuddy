import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FolderSelectionView: View {
    var windowState: WindowState
    var recentFoldersStore: RecentFoldersStore
    @State private var suggestedFolders: [URL] = []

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
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 2)
                    }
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
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, 2)
                    }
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
            suggestedFolders = loadSuggestedFolders()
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

    private func loadSuggestedFolders() -> [URL] {
        let historyFile = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/history.jsonl")
        guard let data = try? Data(contentsOf: historyFile),
              let text = String(data: data, encoding: .utf8) else {
            return []
        }

        let recentPaths = Set(recentFoldersStore.recentFolders.map(\.path))
        var seen = Set<String>()
        var folders: [URL] = []

        for line in text.components(separatedBy: .newlines) where !line.isEmpty {
            guard let lineData = line.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                  let project = json["project"] as? String,
                  !recentPaths.contains(project),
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
