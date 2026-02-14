import Foundation

@Observable
final class RecentFoldersStore {
    static let shared = RecentFoldersStore()

    private static let bookmarksKey = "recentFolderBookmarks"
    private static let maxRecent = 10

    private(set) var recentFolders: [URL] = []

    private init() {
        recentFolders = Self.resolveBookmarks()
    }

    func addFolder(_ url: URL) {
        // Remove existing entry for this folder if present
        recentFolders.removeAll { $0.path == url.path }
        // Insert at front
        recentFolders.insert(url, at: 0)
        // Trim to max
        if recentFolders.count > Self.maxRecent {
            recentFolders = Array(recentFolders.prefix(Self.maxRecent))
        }
        saveBookmarks()
    }

    func removeFolder(_ url: URL) {
        recentFolders.removeAll { $0.path == url.path }
        saveBookmarks()
    }

    // MARK: - Security-Scoped Bookmarks

    private func saveBookmarks() {
        let bookmarkDataArray = recentFolders.compactMap { url -> Data? in
            try? url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
        UserDefaults.standard.set(bookmarkDataArray, forKey: Self.bookmarksKey)
    }

    private static func resolveBookmarks() -> [URL] {
        guard let dataArray = UserDefaults.standard.array(forKey: bookmarksKey) as? [Data] else {
            return []
        }
        return dataArray.compactMap { data in
            var isStale = false
            guard let url = try? URL(
                resolvingBookmarkData: data,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) else {
                return nil
            }
            // Drop stale bookmarks that can't be re-resolved
            if isStale {
                return nil
            }
            return url
        }
    }
}
