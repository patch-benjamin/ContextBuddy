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
        let commandFileName: String
        let displayName: String
    }

    static let skills: [SkillInfo] = [
        SkillInfo(bundledResourceName: "todo-skill", commandFileName: "todo.md", displayName: "/todo"),
        SkillInfo(bundledResourceName: "todo-context-skill", commandFileName: "todo-context.md", displayName: "/todo-context"),
        SkillInfo(bundledResourceName: "todo-all-skill", commandFileName: "todo-all.md", displayName: "/todo-all"),
    ]

    private(set) var skillStatuses: [String: Status] = [:]
    private(set) var dismissed = false

    private let folderPath: String
    private let fm = FileManager.default

    init(folderPath: String) {
        self.folderPath = folderPath
    }

    private func repoCommandPath(for skill: SkillInfo) -> String {
        "\(folderPath)/.claude/commands/\(skill.commandFileName)"
    }

    private func homeCommandPath(for skill: SkillInfo) -> String {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/commands/\(skill.commandFileName)").path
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

        skillStatuses = statuses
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

    var skillSummary: String {
        let needsAction = Self.skills.filter {
            let status = skillStatuses[$0.displayName]
            return status == .notInstalled || status == .outdated
        }
        return needsAction.map { skill in
            let status = skillStatuses[skill.displayName]
            let action = status == .notInstalled ? "install" : "update"
            return "\(skill.displayName) (\(action))"
        }.joined(separator: ", ")
    }

    func install(toRepo: Bool) -> Bool {
        var allSucceeded = true

        for skill in Self.skills {
            let status = skillStatuses[skill.displayName]
            guard status == .notInstalled || status == .outdated else { continue }

            guard let bundled = loadBundledContent(for: skill) else {
                allSucceeded = false
                continue
            }

            let targetPath = toRepo ? repoCommandPath(for: skill) : homeCommandPath(for: skill)
            let targetDir = (targetPath as NSString).deletingLastPathComponent

            do {
                try fm.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
                try bundled.write(toFile: targetPath, atomically: true, encoding: .utf8)
                skillStatuses[skill.displayName] = .upToDate
            } catch {
                allSucceeded = false
            }
        }

        return allSucceeded
    }
}
