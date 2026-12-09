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

/// What kind of reply the user sent. Decides whether we score it or gently re-ask.
@Generable
enum ReplyKind {
    /// Says what they did or what happened in the mission, even briefly.
    case story
    /// Says they skipped it, avoided it, or it didn't happen.
    case didNotDoIt
    /// Asks Moko something, or asks what the question means.
    case questionForCoach
    /// Talks about something unrelated to the mission.
    case offTopic
    /// Gibberish, a lone filler word, or too vague to understand.
    case unclear
}

/// The model's reading of the user's first reply (their story): Courage and Clarity.
@Generable
struct StoryReading {
    @Guide(description: "Kind of reply. story = says what they did or what happened, even briefly, including a plain yes/no to a yes/no question. didNotDoIt = says the mission itself did not happen (skipped it, avoided it, chickened out). questionForCoach = asks the coach something. offTopic = unrelated to the mission. unclear = gibberish or impossible to understand.")
    var kind: ReplyKind
    @Guide(description: "Max 18 words, third person: what the user says they did or what happened. Empty if they said nothing about the mission.")
    var whatHappened: String

    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'courage'.")
    var answersCourageQuestion: Bool
    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'clarity'.")
    var answersClarityQuestion: Bool
    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'presence'.")
    var answersPresenceQuestion: Bool
    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'warmth'.")
    var answersWarmthQuestion: Bool

    @Guide(description: "Did the user say they moved toward the moment (started it, spoke up, went first) or held back?")
    var courageEvidence: Evidence
    @Guide(description: "Courage 0-100 from the anchors. 0 if evidence is missing.", .range(0...100))
    var courage: Int

    @Guide(description: "Did the user say how directly they got their point across (what they said, how many tries)?")
    var clarityEvidence: Evidence
    @Guide(description: "Clarity 0-100 from the anchors. 0 if evidence is missing.", .range(0...100))
    var clarity: Int

    @Guide(description: "How sure and settled the user sounds, 0-100. Hedging ('I guess', 'kind of', 'not sure') lowers it; plain, specific statements raise it.", .range(0...100))
    var confidence: Int
    @Guide(description: "One sentence spoken to the user, starting with 'You', max 22 words. If the skill showed: name the specific thing they did. If it was missing or weak: kindly name one small thing to try next time. Never praise something they did not do.")
    var note: String
}

/// The model's reading of a follow-up reply, for the one skill that question was about.
@Generable
struct FollowUpReading {
    @Guide(description: "Kind of reply. story = says what they did or what happened, even briefly, including a plain yes/no to a yes/no question. didNotDoIt = says the mission itself did not happen (skipped it, avoided it, chickened out). questionForCoach = asks the coach something. offTopic = unrelated to the mission. unclear = gibberish or impossible to understand.")
    var kind: ReplyKind
    @Guide(description: "Max 18 words, third person: what THIS reply says the user did or noticed (not earlier facts). Empty if nothing.")
    var whatHappened: String

    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'courage'.")
    var answersCourageQuestion: Bool
    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'clarity'.")
    var answersClarityQuestion: Bool
    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'presence'.")
    var answersPresenceQuestion: Bool
    @Guide(description: "True if the user's words so far answer QUESTION LIST item 'warmth'.")
    var answersWarmthQuestion: Bool

    @Guide(description: "How clearly this reply shows the TARGET skill.")
    var evidence: Evidence
    @Guide(description: "TARGET skill score 0-100 from its anchor. 0 if evidence is missing.", .range(0...100))
    var score: Int

    @Guide(description: "A different skill this reply clearly shows, or none.")
    var otherSkill: SkillChoice
    @Guide(description: "Score 0-100 for that other skill from its anchor, or 0 for none.", .range(0...100))
    var otherScore: Int

    @Guide(description: "How sure and settled the user sounds, 0-100. Hedging lowers it; plain, specific statements raise it.", .range(0...100))
    var confidence: Int
    @Guide(description: "One sentence spoken to the user, starting with 'You', max 22 words. If the skill showed: name the specific thing they did. If it was missing or weak: kindly name one small thing to try next time. Never praise something they did not do.")
    var note: String
}

/// A skill picked by the model, or none. A closed list, so we never have to parse free text.
@Generable
enum SkillChoice {
    case none, courage, clarity, presence, warmth

    var stat: Stat? {
        switch self {
        case .none: return nil
        case .courage: return .courage
        case .clarity: return .clarity
        case .presence: return .presence
        case .warmth: return .warmth
        }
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
