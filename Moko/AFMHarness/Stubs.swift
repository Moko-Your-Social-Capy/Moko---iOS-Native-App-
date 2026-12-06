// Minimal stand-ins for app types the AFM files touch, so they compile on macOS.
import Foundation
nonisolated enum QuestCategory: String, CaseIterable, Identifiable, Codable, Hashable {
    case work = "Work", dating = "Dating", friends = "Friends", family = "Family", others = "Others"
    var id: String { rawValue }
}
nonisolated enum QuestIntensity: String, Codable, CaseIterable { case easy, medium, hard }
struct InsightsModel { init(courage: Int, clarity: Int, presence: Int, warmth: Int, date: Date) {} }
enum OnboardingAnswer { case yes, no }
import OSLog
extension Logger { static let afm = Logger(subsystem: "harness", category: "AFM") }
