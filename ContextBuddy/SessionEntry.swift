import Foundation

struct SessionEntry: Identifiable {
    let id: String
    let display: String
    let timestamp: Date
    let gitBranch: String?
    let contextPercentLeft: Int?  // 0–100, nil if unknown
    let firstMessage: String?     // first human message in the conversation
    let lastMessage: String?      // last human message in the conversation
    let allHumanMessages: [String] // all human messages in chronological order
}
