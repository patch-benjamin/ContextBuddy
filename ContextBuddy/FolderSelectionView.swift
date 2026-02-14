import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct FolderSelectionView: View {
    var windowState: WindowState
    var recentFoldersStore: RecentFoldersStore

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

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

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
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
}
