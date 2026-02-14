import Foundation

struct SessionEntry: Identifiable {
    let id: String
    let display: String
    let timestamp: Date
    let gitBranch: String?
    let contextPercentLeft: Int?  // 0–100, nil if unknown
}
