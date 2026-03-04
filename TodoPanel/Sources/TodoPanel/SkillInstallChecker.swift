import Foundation

@Observable
final class SkillInstallChecker {
    enum Status {
        case upToDate
        case notInstalled
        case outdated
    }

    private(set) var status: Status = .upToDate
    private(set) var dismissed = false

    private let folderPath: String
    private let fm = FileManager.default

    /// Path to the bundled skill inside the TodoPanel package
    private var bundledSkillPath: String {
        "\(folderPath)/TodoPanel/todo-skill.md"
    }

    /// Path in the repo's .claude/commands/
    private var repoSkillPath: String {
        "\(folderPath)/.claude/commands/todo.md"
    }

    /// Path in the user's home .claude/commands/
    private var homeSkillPath: String {
        fm.homeDirectoryForCurrentUser
            .appendingPathComponent(".claude/commands/todo.md").path
    }

    init(folderPath: String) {
        self.folderPath = folderPath
    }

    func check() {
        guard let bundled = try? String(contentsOfFile: bundledSkillPath, encoding: .utf8) else {
            // Can't find bundled skill — nothing to do
            status = .upToDate
            return
        }

        let repoContent = try? String(contentsOfFile: repoSkillPath, encoding: .utf8)
        let homeContent = try? String(contentsOfFile: homeSkillPath, encoding: .utf8)

        // If neither location has the skill, it's not installed
        if repoContent == nil && homeContent == nil {
            status = .notInstalled
            return
        }

        // If installed somewhere but content differs, it's outdated
        let repoMatch = repoContent == bundled
        let homeMatch = homeContent == bundled

        if !repoMatch && !homeMatch {
            status = .outdated
        } else {
            status = .upToDate
        }
    }

    func dismiss() {
        dismissed = true
    }

    var shouldShowBanner: Bool {
        !dismissed && status != .upToDate
    }

    var buttonLabel: String {
        switch status {
        case .notInstalled: return "Install /todo Skill"
        case .outdated: return "Update /todo Skill"
        case .upToDate: return ""
        }
    }

    func install(toRepo: Bool) -> Bool {
        guard let bundled = try? String(contentsOfFile: bundledSkillPath, encoding: .utf8) else {
            return false
        }

        let targetPath = toRepo ? repoSkillPath : homeSkillPath
        let targetDir = (targetPath as NSString).deletingLastPathComponent

        do {
            try fm.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
            try bundled.write(toFile: targetPath, atomically: true, encoding: .utf8)
            status = .upToDate
            return true
        } catch {
            return false
        }
    }
}
