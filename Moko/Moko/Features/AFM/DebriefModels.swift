//
//  DebriefModels.swift
//  Moko
//
//  The shapes the on-device model fills in during a debrief (`@Generable`), plus the plain
//  values the debrief prompts are built from. The words we send live in DebriefPrompts.swift.
//
//  Properties are generated in declaration order, so "what kind of reply" and evidence come
//  before the scores they justify. The model can read @Guide text but not Swift comments.
//

import Foundation
import FoundationModels

// MARK: - What the model fills in

/// What kind of reply the user sent. Decides whether we assess it, clarify, or respect a refusal.
@Generable
enum ReplyKind {
    /// Says what they did, tried, or what happened in the mission, even briefly.
    case story
    /// Says they skipped it, avoided it, backed out, or it didn't happen.
    case didNotDoIt
    /// Ambiguous reply where we cannot tell what happened (e.g. "Nothing.").
    case needsClarification
    /// Asks Moko something, or asks what the question means.
    case questionForCoach
    /// Talks about something unrelated to the mission, or complains about the app.
    case offTopic
    /// Understandable reply that has no assessable behavioural info (e.g. "I don't know").
    case insufficientEvidence
    /// User declines to answer (e.g. "I don't want to answer").
    case refusal
    /// Gibberish, a lone filler word, or impossible to understand.
    case unclear

    /// Maps the model's enum case into the unified scoring classification.
    var classification: ReplyClassification {
        switch self {
        case .story: return .substantive
        case .didNotDoIt: return .didNotDoIt
        case .needsClarification: return .needsClarification
        case .questionForCoach: return .questionForCoach
        case .offTopic: return .offTopic
        case .insufficientEvidence: return .insufficientEvidence
        case .refusal: return .refusal
        case .unclear: return .gibberish
        }
    }
}

/// How one reply shows one skill. The quote and evidence come first, so the score is justified
/// before it is written. Swift validates the quote, rationale, range, and partial cap in Scoring.swift.
@Generable
struct SkillReading {
    @Guide(description: "The user's own words from THIS reply that show this skill, copied exactly, max 12 words. Empty if evidence is missing.")
    var quote: String
    @Guide(description: "clear = the reply names a concrete action or detail for this skill; partial = only implied or vague; missing = nothing about this skill (most replies show only one or two skills).")
    var evidence: Evidence
    @Guide(description: "Integer 0-100 from this skill's anchor. Must be null when evidence is missing.")
    var rawScore: Int?
    @Guide(description: "Concise reason (max 15 words) explicitly linked to the quote. Empty if evidence is missing.")
    var rationale: String
}

/// The model's reading of one reply (the opening story or a follow-up), for ALL four skills,
/// so every answer can add evidence for any skill, not just the one the question was about.
@Generable
struct ReplyReading {
    @Guide(description: "Kind of reply. story = describes what they did, tried, or what happened. didNotDoIt = mission itself did not happen (avoided, backed out, no opportunity, or safety choice). needsClarification = ambiguous (e.g. 'Nothing'). questionForCoach = asks the coach something. offTopic = unrelated to the mission or app complaints. insufficientEvidence = understandable but no behavioural info ('I don't know', 'can't remember'). refusal = user does not want to answer. unclear = gibberish or impossible to understand.")
    var kind: ReplyKind
    @Guide(description: "Max 18 words, neutral third person: what THIS reply says the user did or noticed (not earlier facts). Empty if nothing.")
    var whatHappened: String

    @Guide(description: "COURAGE in this reply: did they move toward the moment when opportunity and choice were present, or hold back? External barriers or safety choices are not automatically low Courage.")
    var courage: SkillReading
    @Guide(description: "CLARITY in this reply: how directly they got their point across (their words, how many sentences or tries).")
    var clarity: SkillReading
    @Guide(description: "PRESENCE in this reply: what they noticed about the other person's reaction or words, or whether they were stuck in their own head.")
    var presence: SkillReading
    @Guide(description: "WARMTH in this reply: whether they showed consideration or interest in the other person, or made it mutual.")
    var warmth: SkillReading

    @Guide(description: "Internal calibration 0-100: how directly this reply addressed the coach's question.", .range(0...100))
    var relevanceConfidence: Int
    @Guide(description: "One sentence spoken to the user, starting with 'You', max 22 words. Name the specific thing they did well, or kindly name one small thing to try next time. Never praise something they did not do.")
    var note: String

    /// The four readings keyed by skill, so Swift can loop over them.
    var skills: [Stat: SkillReading] {
        [.courage: courage, .clarity: clarity, .presence: presence, .warmth: warmth]
    }
}

/// Moko's reply when the user's message missed the question: respond, then re-ask.
@Generable
struct RedirectReply {
    @Guide(description: "One short, kind sentence, max 20 words, responding to what the user actually said.")
    var reaction: String
    @Guide(description: "The last question asked again in simpler, different words, max 20 words, ending with a question mark.")
    var question: String
}

/// Moko's next follow-up question, written from the mission and what the user just said.
@Generable
struct FollowUpQuestion {
    // Generated first, so the question is anchored on something real the user said.
    @Guide(description: "A short detail copied from the user's replies (a person, an action, a moment) that the next question builds on. Empty if they gave none.")
    var detail: String
    @Guide(description: "One question, max 22 words, ending with a question mark. It asks about the TARGET SKILL in this mission, builds on the detail, and is easy to answer with one concrete thing they did or noticed.")
    var question: String
}

/// The heart of Moko's last message. Swift adds a send-off, so it never sounds canned or vague.
@Generable
struct ClosingReflection {
    @Guide(description: "One sentence starting with 'You', max 28 words: one or two concrete things the user did or noticed in the mission, in your own words. No question, no advice.")
    var reflection: String
}

/// The Insights screen's four short write-ups.
@Generable
struct ParametersAnalysisReport {
    @Guide(description: "Courage (moving toward social moments): 1-2 sentences, max 35 words, second person.")
    var courageAnalysis: String
    @Guide(description: "Clarity (saying it directly): 1-2 sentences, max 35 words, second person.")
    var clarityAnalysis: String
    @Guide(description: "Presence (attention on the other person): 1-2 sentences, max 35 words, second person.")
    var presenceAnalysis: String
    @Guide(description: "Warmth (genuine, two-way connection): 1-2 sentences, max 35 words, second person.")
    var warmthAnalysis: String
}

// MARK: - What the prompts know about the mission

/// Everything the debrief prompts need to know about the mission being talked about.
struct AFMDebriefContext: Sendable {
    let title: String
    let scene: String
    let who: String
    let goal: String
    /// The Mission Bank situation: supplies one vetted probe question per skill.
    let template: MissionTemplate
    /// User's first name for the greeting. Empty = no name.
    let userName: String

    init(title: String, scene: String = "", who: String = "", goal: String = "",
         template: MissionTemplate? = nil, userName: String = "") {
        self.title = title
        self.scene = scene
        self.who = who
        self.goal = goal
        self.template = template ?? MissionBank.all[0]
        self.userName = userName
    }

    /// The mission in a few labelled lines, shared by every prompt.
    var brief: String {
        var lines = ["MISSION: \(title.sanitizedForPrompt(limit: 120))"]
        if !scene.isEmpty { lines.append("SCENE: \(scene.sanitizedForPrompt(limit: 300))") }
        if !who.isEmpty { lines.append("WHO: \(who.sanitizedForPrompt(limit: 100))") }
        if !goal.isEmpty { lines.append("GOAL: \(goal.sanitizedForPrompt(limit: 300))") }
        return lines.joined(separator: "\n")
    }
}

/// One exchange in the chat: what Moko asked and what the user answered.
struct DebriefTurn: Sendable, Equatable {
    var coach: String
    var user: String
}
