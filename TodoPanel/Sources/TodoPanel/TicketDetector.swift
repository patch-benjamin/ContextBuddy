import Foundation

public enum TicketDetector {
    /// Detect ticket ID from the current git branch in the given folder
    public static func detect(in folderPath: String) -> String? {
        // Run git to get current branch
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.arguments = ["rev-parse", "--abbrev-ref", "HEAD"]
        process.currentDirectoryURL = URL(fileURLWithPath: folderPath)
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let branch = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !branch.isEmpty,
              branch != "main",
              branch != "master" else {
            return nil
        }

        // Try to extract APPS-#### pattern
        if let range = branch.range(of: #"APPS-\d+"#, options: .regularExpression) {
            return String(branch[range])
        }

        // Fall back to full branch name
        return branch
    }

    /// Check if a ticket folder exists for the given ID
    public static func ticketFolderExists(in folderPath: String, ticketID: String) -> Bool {
        let ticketDir = "\(folderPath)/.claude/tickets/\(ticketID)"
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: ticketDir, isDirectory: &isDir) && isDir.boolValue
    }
}
