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
        /// The command file name (e.g. "todo" → todo.md)
        let fileName: String
        let displayName: String
    }

    static let skills: [SkillInfo] = [
        SkillInfo(bundledResourceName: "todo-skill", fileName: "todo.md", displayName: "/todo"),
        SkillInfo(bundledResourceName: "todo-context-skill", fileName: "todo-context.md", displayName: "/todo-context"),
        SkillInfo(bundledResourceName: "todo-all-skill", fileName: "todo-all.md", displayName: "/todo-all"),
        SkillInfo(bundledResourceName: "todo-ref-skill", fileName: "todo-ref.md", displayName: "/todo-ref"),
    ]

    private(set) var skillStatuses: [String: Status] = [:]
    private(set) var dismissed = false

    private let folderPath: String
    private let fm = FileManager.default

    init(folderPath: String) {
        self.folderPath = folderPath
    }

    private func repoCommandPath(for skill: SkillInfo) -> String {
        "\(folderPath)/.claude/commands/\(skill.fileName)"
    }

    private func homeCommandPath(for skill: SkillInfo) -> String {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/commands/\(skill.fileName)").path
    }

    private func repoCommandsFolder() -> String {
        "\(folderPath)/.claude/commands"
    }

    private func homeCommandsFolder() -> String {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/commands").path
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

            let repoContent = try? String(contentsOfFile: repoCommandPath(for: skill), encoding: .utf8)
            let homeContent = try? String(contentsOfFile: homeCommandPath(for: skill), encoding: .utf8)

            if repoContent == nil && homeContent == nil {
                statuses[skill.displayName] = .notInstalled
            } else if repoContent != bundled && homeContent != bundled {
                statuses[skill.displayName] = .outdated
            } else {
                statuses[skill.displayName] = .upToDate
            }
        }

        // Check for stale commands that are no longer in the manifest
        checkForStaleCommands(in: repoCommandsFolder(), statuses: &statuses)
        checkForStaleCommands(in: homeCommandsFolder(), statuses: &statuses)

        skillStatuses = statuses
    }

    /// Detects command files in the commands folder that aren't in the current manifest.
    private func checkForStaleCommands(in commandsPath: String, statuses: inout [String: Status]) {
        guard fm.fileExists(atPath: commandsPath),
              let contents = try? fm.contentsOfDirectory(atPath: commandsPath) else { return }

        let knownFileNames = Set(Self.skills.map(\.fileName))
        for entry in contents where entry.hasSuffix(".md") && !knownFileNames.contains(entry) {
            // Only flag files that look like our old commands (todo-*.md pattern)
            let baseName = (entry as NSString).deletingPathExtension
            if baseName.hasPrefix("todo") {
                let displayName = "/\(baseName)"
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
    /// Checks ALL skills (not just actionable ones) to determine where
    /// the user has been installing skills, so the preferred button matches.
    /// Returns true → repo, false → home, nil → fresh install (no files anywhere).
    var existingSkillsInRepo: Bool? {
        var foundInRepo = false
        var foundInHome = false

        for skill in Self.skills {
            let repoExists = fm.fileExists(atPath: repoCommandPath(for: skill))
            let homeExists = fm.fileExists(atPath: homeCommandPath(for: skill))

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
        // Clean up legacy .claude/skills/todoApp/ directories from before this migration
        cleanupLegacySkills(toRepo: toRepo)

        let commandsDir = toRepo ? repoCommandsFolder() : homeCommandsFolder()
        var allSucceeded = true

        for skill in Self.skills {
            guard let bundled = loadBundledContent(for: skill) else {
                allSucceeded = false
                continue
            }

            let targetPath = toRepo ? repoCommandPath(for: skill) : homeCommandPath(for: skill)

            do {
                try fm.createDirectory(atPath: commandsDir, withIntermediateDirectories: true)
                try bundled.write(toFile: targetPath, atomically: true, encoding: .utf8)
                skillStatuses[skill.displayName] = .upToDate
            } catch {
                allSucceeded = false
            }
        }

        // Remove stale command files (e.g. renamed/removed commands)
        removeStaleCommands(in: commandsDir)

        // Clear any stale entries from the status map
        let knownDisplayNames = Set(Self.skills.map(\.displayName))
        for key in skillStatuses.keys where !knownDisplayNames.contains(key) {
            skillStatuses.removeValue(forKey: key)
        }

        return allSucceeded
    }

    /// Remove stale todo-prefixed command files not in the current manifest.
    private func removeStaleCommands(in commandsDir: String) {
        guard let contents = try? fm.contentsOfDirectory(atPath: commandsDir) else { return }
        let knownFileNames = Set(Self.skills.map(\.fileName))
        for entry in contents where entry.hasSuffix(".md") && !knownFileNames.contains(entry) {
            let baseName = (entry as NSString).deletingPathExtension
            if baseName.hasPrefix("todo") {
                try? fm.removeItem(atPath: "\(commandsDir)/\(entry)")
            }
        }
    }

    /// Remove old .claude/skills/todoApp/ directories from before the commands migration.
    private func cleanupLegacySkills(toRepo: Bool) {
        let legacyPath: String
        if toRepo {
            legacyPath = "\(folderPath)/.claude/skills/todoApp"
        } else {
            legacyPath = fm.homeDirectoryForCurrentUser
                .appendingPathComponent(".claude/skills/todoApp").path
        }
        if fm.fileExists(atPath: legacyPath) {
            try? fm.removeItem(atPath: legacyPath)
        }
    }
}
