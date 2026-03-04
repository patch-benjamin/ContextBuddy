import Foundation

@Observable
final class SkillInstallChecker {
    enum Status {
        case upToDate
        case notInstalled
        case outdated
    }

    struct SkillInfo {
        let bundledResourceName: String
        /// The skill directory name inside todoApp/ (e.g. "todo" → todoApp/todo/SKILL.md)
        let skillDirName: String
        let displayName: String
    }

    /// The managed folder name inside .claude/skills/
    static let managedFolderName = "todoApp"

    static let skills: [SkillInfo] = [
        SkillInfo(bundledResourceName: "todo-skill", skillDirName: "todo", displayName: "/todo"),
        SkillInfo(bundledResourceName: "todo-context-skill", skillDirName: "todo-context", displayName: "/todo-context"),
        SkillInfo(bundledResourceName: "todo-all-skill", skillDirName: "todo-all", displayName: "/todo-all"),
        SkillInfo(bundledResourceName: "todo-ref-skill", skillDirName: "todo-ref", displayName: "/todo-ref"),
    ]

    private(set) var skillStatuses: [String: Status] = [:]
    private(set) var dismissed = false

    private let folderPath: String
    private let fm = FileManager.default

    init(folderPath: String) {
        self.folderPath = folderPath
    }

    private func repoSkillPath(for skill: SkillInfo) -> String {
        "\(folderPath)/.claude/skills/\(Self.managedFolderName)/\(skill.skillDirName)/SKILL.md"
    }

    private func homeSkillPath(for skill: SkillInfo) -> String {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/skills/\(Self.managedFolderName)/\(skill.skillDirName)/SKILL.md").path
    }

    private func repoManagedFolder() -> String {
        "\(folderPath)/.claude/skills/\(Self.managedFolderName)"
    }

    private func homeManagedFolder() -> String {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/skills/\(Self.managedFolderName)").path
    }

    private func loadBundledContent(for skill: SkillInfo) -> String? {
        #if DEBUG
        // In debug builds, read directly from the source repo so changes
        // are picked up without a clean Xcode rebuild.
        let sourcePath = "\(Self.repoResourcesPath)/\(skill.bundledResourceName).md"
        if let content = try? String(contentsOfFile: sourcePath, encoding: .utf8) {
            return content
        }
        #endif
        guard let url = Bundle.module.url(forResource: skill.bundledResourceName, withExtension: "md") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    #if DEBUG
    private static let repoResourcesPath = "/Users/benjamin.apatch/Git/ContextBuddy/TodoPanel/Sources/TodoPanel/Resources"
    #endif

    func check() {
        var statuses: [String: Status] = [:]

        for skill in Self.skills {
            guard let bundled = loadBundledContent(for: skill) else {
                statuses[skill.displayName] = .upToDate
                continue
            }

            let repoContent = try? String(contentsOfFile: repoSkillPath(for: skill), encoding: .utf8)
            let homeContent = try? String(contentsOfFile: homeSkillPath(for: skill), encoding: .utf8)

            if repoContent == nil && homeContent == nil {
                statuses[skill.displayName] = .notInstalled
            } else if repoContent != bundled && homeContent != bundled {
                statuses[skill.displayName] = .outdated
            } else {
                statuses[skill.displayName] = .upToDate
            }
        }

        // Check for stale skills in the managed folder that are no longer in the manifest
        checkForStaleSkills(in: repoManagedFolder(), statuses: &statuses)
        checkForStaleSkills(in: homeManagedFolder(), statuses: &statuses)

        skillStatuses = statuses
    }

    /// Detects skill directories in the managed folder that aren't in the current manifest.
    private func checkForStaleSkills(in managedPath: String, statuses: inout [String: Status]) {
        guard fm.fileExists(atPath: managedPath),
              let contents = try? fm.contentsOfDirectory(atPath: managedPath) else { return }

        let knownDirNames = Set(Self.skills.map(\.skillDirName))
        for entry in contents where !knownDirNames.contains(entry) {
            let skillMdPath = "\(managedPath)/\(entry)/SKILL.md"
            if fm.fileExists(atPath: skillMdPath) {
                // This is a skill directory that's no longer in our manifest — mark for removal
                let displayName = "/\(entry)"
                if statuses[displayName] == nil {
                    statuses[displayName] = .outdated
                }
            }
        }
    }

    func dismiss() {
        dismissed = true
    }

    var shouldShowBanner: Bool {
        !dismissed && skillStatuses.values.contains(where: { $0 != .upToDate })
    }

    var hasAnyNotInstalled: Bool {
        skillStatuses.values.contains(where: { $0 == .notInstalled })
    }

    var notInstalledCount: Int {
        skillStatuses.values.filter { $0 == .notInstalled }.count
    }

    var outdatedCount: Int {
        skillStatuses.values.filter { $0 == .outdated }.count
    }

    var buttonLabel: String {
        let installs = notInstalledCount
        let updates = outdatedCount

        if installs > 0 && updates > 0 {
            return "Install \(installs), update \(updates) skill\(updates == 1 ? "" : "s")"
        } else if installs > 0 {
            return "Install \(installs) skill\(installs == 1 ? "" : "s")"
        } else if updates > 0 {
            return "Update \(updates) skill\(updates == 1 ? "" : "s")"
        }
        return ""
    }

    var alertTitle: String {
        let installs = notInstalledCount
        let updates = outdatedCount

        if installs > 0 && updates > 0 {
            return "Install & Update Skills"
        } else if installs > 0 {
            return "Install Skills"
        } else {
            return "Update Skills"
        }
    }

    /// Whether existing skills are primarily installed at the repo level.
    /// Returns true if any actionable skill is found in the repo location,
    /// false if they're only at home level, or nil if none are installed (fresh install).
    var existingSkillsInRepo: Bool? {
        var foundInRepo = false
        var foundInHome = false

        for skill in Self.skills {
            let status = skillStatuses[skill.displayName]
            guard status == .outdated else { continue }

            let repoExists = fm.fileExists(atPath: repoSkillPath(for: skill))
            let homeExists = fm.fileExists(atPath: homeSkillPath(for: skill))

            if repoExists { foundInRepo = true }
            if homeExists { foundInHome = true }
        }

        if foundInRepo { return true }
        if foundInHome { return false }
        return nil // fresh install — no existing files
    }

    var skillSummary: String {
        var parts: [String] = []

        // Current skills that need install/update
        for skill in Self.skills {
            let status = skillStatuses[skill.displayName]
            if status == .notInstalled {
                parts.append("\(skill.displayName) (install)")
            } else if status == .outdated {
                parts.append("\(skill.displayName) (update)")
            }
        }

        // Stale skills that will be removed
        let knownDisplayNames = Set(Self.skills.map(\.displayName))
        for (name, status) in skillStatuses where !knownDisplayNames.contains(name) && status == .outdated {
            parts.append("\(name) (remove)")
        }

        return parts.joined(separator: ", ")
    }

    func install(toRepo: Bool) -> Bool {
        let managedPath = toRepo ? repoManagedFolder() : homeManagedFolder()

        // Wipe the entire managed folder to remove stale/renamed skills
        if fm.fileExists(atPath: managedPath) {
            try? fm.removeItem(atPath: managedPath)
        }

        // Also clean up legacy .claude/commands/ files from before the migration
        cleanupLegacyCommands(toRepo: toRepo)

        var allSucceeded = true

        for skill in Self.skills {
            guard let bundled = loadBundledContent(for: skill) else {
                allSucceeded = false
                continue
            }

            let targetPath = toRepo ? repoSkillPath(for: skill) : homeSkillPath(for: skill)
            let targetDir = (targetPath as NSString).deletingLastPathComponent

            do {
                try fm.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
                try bundled.write(toFile: targetPath, atomically: true, encoding: .utf8)
                skillStatuses[skill.displayName] = .upToDate
            } catch {
                allSucceeded = false
            }
        }

        // Clear any stale entries from the status map
        let knownDisplayNames = Set(Self.skills.map(\.displayName))
        for key in skillStatuses.keys where !knownDisplayNames.contains(key) {
            skillStatuses.removeValue(forKey: key)
        }

        return allSucceeded
    }

    /// Remove old .claude/commands/ files from before the skills migration.
    private static let legacyCommandFileNames = ["todo.md", "todo-context.md", "todo-all.md", "todo-ref.md"]

    private func cleanupLegacyCommands(toRepo: Bool) {
        for fileName in Self.legacyCommandFileNames {
            let path: String
            if toRepo {
                path = "\(folderPath)/.claude/commands/\(fileName)"
            } else {
                path = fm.homeDirectoryForCurrentUser
                    .appendingPathComponent(".claude/commands/\(fileName)").path
            }
            if fm.fileExists(atPath: path) {
                try? fm.removeItem(atPath: path)
            }
        }
    }
}
