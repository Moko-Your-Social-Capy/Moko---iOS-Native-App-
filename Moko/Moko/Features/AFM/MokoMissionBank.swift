//
//  MokoMissionBank.swift
//  Moko
//
//  The shared AFM vocabulary (`Stat`, `Difficulty`, `MissionTemplate`) and the
//  20-situation Mission Bank (v2) from "Lowkey-Mission-Bank-Followups.pdf".
//
//  The bank is the source for mission planning, goals, the debrief main question
//  and the per-stat follow-up questions. AFM rewords these; it never makes
//  missions up from nothing (see MissionCardService.swift for the checked exception).
//
//  To add a mission: add one `t(...)` line in the right category below.
//

import Foundation

// MARK: - Core vocab

/// The four social skills Moko measures.
enum Stat: String, CaseIterable, Codable, Hashable, Sendable {
    case courage, clarity, presence, warmth

    /// "Courage", "Clarity", ...
    var title: String { rawValue.capitalized }

    /// Definitions from the Moko onboarding tagging doc.
    var definition: String {
        switch self {
        case .courage:  return "Approach versus avoidance: moving toward a feared social moment instead of avoiding it."
        case .clarity:  return "Direct, concise communication: saying what you mean without hedging or over-explaining."
        case .presence: return "Being in the moment with the other person instead of self-monitoring or planning what to say next."
        case .warmth:   return "Genuine engagement and openness: taking in the other person's perspective and sharing appropriately."
        }
    }
}

// Note: QuestCategory is declared in QuestModels.swift:
// (.work, .dating, .friends, .family, .others)

/// How hard a mission is. Mirrors `QuestIntensity` (the SwiftData side).
enum Difficulty: String, CaseIterable, Codable, Hashable, Sendable {
    case easy, medium, hard
}

// Convert between `Difficulty` (AFM side) and `QuestIntensity` (saved on `Quest`).
extension Difficulty {
    init(intensity: QuestIntensity) {
        switch intensity {
        case .easy: self = .easy
        case .medium: self = .medium
        case .hard: self = .hard
        }
    }

    var intensity: QuestIntensity {
        switch self {
        case .easy: return .easy
        case .medium: return .medium
        case .hard: return .hard
        }
    }
}

/// One situation in the bank.
struct MissionTemplate: Identifiable, Hashable, Sendable {
    let id: String
    let category: QuestCategory
    /// Lower bound of the bank's tier: 1 (1–3), 4 (4–7), 8 (8–12), 13 (13+).
    let tierLow: Int
    /// Ages this situation suits.
    let ageRange: ClosedRange<Int>
    /// Which life stages this situation fits (empty = any life stage).
    let lifeStages: Set<LifeStage>
    /// Which relationship statuses this situation fits (empty = any status).
    let relationships: Set<RelationshipStatus>
    let title: String
    let scene: String
    let who: String
    let goal: String
    /// One closed, concrete debrief question per stat (non-rumination constraint, Section 14.1).
    let followUps: [Stat: String]

    /// Bank tiers → app difficulty. Tune freely.
    var difficulty: Difficulty {
        if tierLow <= 3 { return .easy }
        if tierLow <= 7 { return .medium }
        return .hard
    }

    /// True when this template is appropriate for the user's life stage, relationship and age.
    func fits(_ persona: UserPersona) -> Bool {
        // Age check: minors must always be inside the template's age range.
        if persona.age > 0 {
            if persona.isMinor && !ageRange.contains(persona.age) { return false }
            if !ageRange.contains(persona.age) { return false }
        }
        // Life stage check: if the template targets specific stages, the user must match one.
        if !lifeStages.isEmpty, let stage = persona.lifeStage, stage != .preferNotToSay {
            if !lifeStages.contains(stage) { return false }
        }
        // Skip office/manager/college-specific templates when the user chose "prefer not to say".
        if !lifeStages.isEmpty, (persona.lifeStage == nil || persona.lifeStage == .preferNotToSay) {
            return false
        }
        // Relationship check: block committed-partner templates for single users and vice versa.
        if !relationships.isEmpty, let status = persona.relationship, status != .preferNotToSay {
            if !relationships.contains(status) { return false }
        }
        // Minors should never receive dating templates.
        if persona.isMinor && category == .dating {
            return false
        }
        return true
    }
}

// MARK: - Bank

enum MissionBank {
    /// The template with this id, or nil if the id is unknown.
    static func template(id: String) -> MissionTemplate? { all.first { $0.id == id } }

    /// The bank situation closest to a quest: an exact title match, else the one in `category`
    /// sharing the most words with the title and notes. Used when no saved briefing names it.
    static func closestTemplate(
        title: String,
        text: String,
        category: QuestCategory,
        persona: UserPersona? = nil
    ) -> MissionTemplate {
        let pool = persona.map { eligibleTemplates(for: $0, category: category) } ?? templates(in: category)
        let candidates = pool.isEmpty ? all : pool
        if let exact = candidates.first(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) {
            return exact
        }
        return ranked(title: title, text: text, category: category, persona: persona).first ?? candidates[0]
    }

    /// Templates in `category` (all of them for `.others`), best word match first.
    static func ranked(
        title: String,
        text: String,
        category: QuestCategory,
        persona: UserPersona? = nil
    ) -> [MissionTemplate] {
        // Words of 4+ letters, cut to 5 letters so "declining" matches "decline".
        func stems(_ s: String) -> Set<Substring> {
            Set(s.lowercased().split(whereSeparator: { !$0.isLetter }).filter { $0.count >= 4 }.map { $0.prefix(5) })
        }
        let wanted = stems(title + " " + text)
        let pool = persona.map { eligibleTemplates(for: $0, category: category) } ?? templates(in: category)
        let scored = (pool.isEmpty ? all : pool).enumerated().map { index, t in
            (t, stems("\(t.title) \(t.scene) \(t.who) \(t.goal)").intersection(wanted).count, index)
        }
        // Most shared words first; bank order breaks ties so the result never changes between runs.
        return scored.sorted { ($0.1, -$0.2) > ($1.1, -$1.2) }.map(\.0)
    }

    /// Templates in a category (`.others` means "any category"), optionally only those suiting `age`.
    static func templates(in category: QuestCategory, age: Int? = nil) -> [MissionTemplate] {
        let pool = (category == .others) ? all : all.filter { $0.category == category }
        return pool.filter { t in
            age.map { t.ageRange.contains($0) } ?? true
        }
    }

    /// Templates filtered strictly by the user's persona (life stage, relationship and age).
    /// When `category` is `.others` or nil, all allowed daily categories are searched.
    /// If age alone empties the pool (for example, a 32-year-old college student), relaxes
    /// the age cap while ALWAYS keeping life-stage, relationship and minor-safety checks.
    static func eligibleTemplates(for persona: UserPersona, category: QuestCategory? = nil) -> [MissionTemplate] {
        let base: [MissionTemplate]
        if let category, category != .others {
            base = all.filter { $0.category == category }
        } else {
            let allowed = Set(persona.allowedDailyCategories)
            base = all.filter { allowed.contains($0.category) }
        }
        let strict = base.filter { $0.fits(persona) }
        if !strict.isEmpty { return strict }

        // Age-relaxed fallback: keep lifeStage, relationship and minor-safety rules strict.
        var noAge = persona
        noAge.age = persona.isMinor ? persona.age : 0
        let personaOnly = base.filter { $0.fits(noAge) }
        if !personaOnly.isEmpty { return personaOnly }

        // Last resort: safe general friends/family pool (never leak mismatched work/dating cards).
        return all.filter { ($0.category == .friends || $0.category == .family) && $0.fits(noAge) }
    }

    /// Which situations train each social move, so a custom quest can be matched by what the user
    /// has to DO, not by its words. Every template appears exactly once.
    static let templateIDsByMove: [SocialMove: [String]] = [
        .askFor: ["family-ask-help", "dating-exclusivity", "friends-admit-dont-know"],
        .sayNo: ["work-decline-extra", "college-decline-extra-task", "business-decline-scope-creep",
                 "friends-turn-down-plan", "family-visit-boundary", "dating-end-it"],
        .speakUp: ["work-speak-up-meeting", "college-speak-up-seminar", "business-follow-up-client"],
        .startConversation: ["work-introduce-new-job", "college-introduce-new-class", "dating-first-message"],
        .invite: ["friends-suggest-hangout", "dating-suggest-place"],
        .shareFeeling: ["family-share-small", "dating-name-what-you-felt", "dating-partner-appreciation"],
        .correctSomeone: ["work-correct-boss", "college-clarify-project-role", "business-clarify-delivery",
                          "family-correct-narrative"],
        .raiseProblem: ["friends-say-hurt", "work-feedback-after-mistake", "college-feedback-professor",
                        "friends-bring-up-distance", "family-unspoken-thing"],
    ]

    /// The situation that trains `move`: one in the user's own life area and persona if there is one,
    /// else the first fitting candidate. Never picks an office card for a college student.
    static func template(for move: SocialMove, category: QuestCategory, persona: UserPersona? = nil) -> MissionTemplate? {
        let candidates = (templateIDsByMove[move] ?? []).compactMap { template(id: $0) }
        if let persona {
            let fitting = candidates.filter { $0.fits(persona) }
            if let exact = fitting.first(where: { $0.category == category }) { return exact }
            if let first = fitting.first { return first }
        }
        return candidates.first { $0.category == category } ?? candidates.first
    }

    /// Every situation. Follow-up labels: c = Courage, cl = Clarity, p = Presence, w = Warmth.
    static let all: [MissionTemplate] = [

        // ───────── WORK (JOB) ─────────
        t("work-speak-up-meeting", .work, 1, 18...100, "Speak Up in a Meeting",
          stages: [.job],
          scene: "A small team meeting; you have an idea forming.",
          who: "3–4 coworkers.",
          goal: "Say one idea out loud before the meeting ends.",
          c: "Did you say the idea before someone else spoke, or after a pause?",
          cl: "How many sentences did it take you to say the idea?",
          p: "What's one thing a teammate did right after you spoke (nodded, wrote it down, asked a question)?",
          w: "Did you credit or build on anyone else's earlier comment when you spoke?"),

        t("work-decline-extra", .work, 4, 18...100, "Decline Extra Work",
          stages: [.job],
          scene: "Your manager asks you to take on one more task at 5pm.",
          who: "Your manager.",
          goal: "Say no without a long justification.",
          c: "Did you say no in your first sentence, or agree first and walk it back?",
          cl: "What were the exact words you used to say no?",
          p: "What was your manager's reaction right after you said no?",
          w: "Did you acknowledge their situation before or after declining?"),

        t("work-introduce-new-job", .work, 4, 18...100, "Introduce Yourself at a New Job",
          stages: [.job],
          scene: "First day in an open office.",
          who: "A teammate you haven't met.",
          goal: "Introduce yourself first, before they do.",
          c: "Who said their name first — you or them?",
          cl: "Did you state your name and role in one sentence, or did it take more?",
          p: "What's one detail you noticed about them before you spoke?",
          w: "Did you ask them a question about themselves within the first minute?"),

        t("work-correct-boss", .work, 8, 20...100, "Correct Your Boss",
          stages: [.job],
          scene: "Your manager misstates a fact about your work in front of the team.",
          who: "Your manager and team.",
          goal: "Correct the record once, calmly.",
          c: "Did you correct it in the same conversation, or let it go and plan to fix it later?",
          cl: "Did you state the correction in one sentence, or hedge first?",
          p: "How did your manager react right after you corrected them?",
          w: "Did you phrase it to protect their standing (“I think what happened was…”) or state it flatly?"),

        t("work-feedback-after-mistake", .work, 13, 20...100, "Ask for Feedback After a Mistake",
          stages: [.job],
          scene: "You made a visible error on a project.",
          who: "Your manager.",
          goal: "Bring it up yourself and ask how to improve.",
          c: "Did you bring it up, or did they bring it up first?",
          cl: "Did you name the specific mistake, or describe it vaguely?",
          p: "What was their first reaction when you brought it up?",
          w: "Did you ask how it affected them or the team, not just how to fix it for you?"),

        // ───────── WORK (COLLEGE) ─────────
        t("college-speak-up-seminar", .work, 1, 16...35, "Speak Up in a Seminar",
          stages: [.college],
          scene: "A small class or seminar discussion; you have one thought on the reading.",
          who: "3–4 classmates and your professor.",
          goal: "Share one idea or question out loud before class ends.",
          c: "Did you raise your hand before someone else jumped in, or wait for a pause?",
          cl: "How many sentences did it take to share your thought?",
          p: "What's one thing a classmate or your professor did right after you spoke?",
          w: "Did you build on what another classmate said before adding your point?"),

        t("college-decline-extra-task", .work, 4, 16...35, "Decline Extra Group Work",
          stages: [.college],
          scene: "A group-project classmate asks you to finish their slides the night before the deadline.",
          who: "A classmate from your project group.",
          goal: "Say no clearly without a long excuse.",
          c: "Did you say no in your first sentence, or agree first and walk it back?",
          cl: "What exact words did you use to hold your limit?",
          p: "How did your classmate react right after you said no?",
          w: "Did you suggest a fair split or check-in alongside declining?"),

        t("college-introduce-new-class", .work, 4, 16...35, "Meet Someone in a New Class",
          stages: [.college],
          scene: "Finding a seat before a lecture starts.",
          who: "A classmate sitting next to you.",
          goal: "Introduce yourself first before the lecture begins.",
          c: "Who said their name first — you or them?",
          cl: "Did you share your name and major in one simple sentence?",
          p: "What's one detail you noticed about them or the class before you spoke?",
          w: "Did you ask them one question about the class or their week?"),

        t("college-clarify-project-role", .work, 8, 16...35, "Clarify a Group Project Mix-Up",
          stages: [.college],
          scene: "During a group check-in, a classmate mixes up which section is yours.",
          who: "Your project group.",
          goal: "Correct which part you're covering once, calmly.",
          c: "Did you speak up in the group check-in, or wait to text them later?",
          cl: "Did you state the correction in one clear sentence?",
          p: "How did the group respond right after you spoke?",
          w: "Did you keep the tone collaborative instead of sharp?"),

        t("college-feedback-professor", .work, 13, 17...35, "Ask for Feedback After Class",
          stages: [.college],
          scene: "You got a lower grade than expected on an assignment.",
          who: "Your professor or TA.",
          goal: "Ask them what specific part to improve next time.",
          c: "Did you walk up after class or wait until the next assignment?",
          cl: "Did you ask about one specific section, or ask vaguely how to do better?",
          p: "What was the first thing they pointed out when you asked?",
          w: "Did you thank them specifically for the feedback?"),

        // ───────── WORK (BUSINESS) ─────────
        t("business-follow-up-client", .work, 1, 18...100, "Share a Proposal Update",
          stages: [.business],
          scene: "A client or customer has been quiet since you sent a quote.",
          who: "A client or customer.",
          goal: "Send one short check-in asking where things stand.",
          c: "Did you send the follow-up today instead of waiting another week?",
          cl: "Did you state the question in one or two direct sentences?",
          p: "What specific detail from their reply did you notice?",
          w: "Did you give them an easy out if the timing isn't right?"),

        t("business-decline-scope-creep", .work, 4, 18...100, "Set a Boundary on Extra Scope",
          stages: [.business],
          scene: "A client asks for one extra request outside what you agreed to.",
          who: "A client or customer.",
          goal: "Say no or quote it separately in one clear sentence.",
          c: "Did you state the boundary directly instead of agreeing out of guilt?",
          cl: "What exact sentence did you use to name the limit?",
          p: "How did the client respond right after you said it?",
          w: "Did you acknowledge their goal while holding your boundary?"),

        t("business-clarify-delivery", .work, 8, 18...100, "Clarify a Supplier Mix-Up",
          stages: [.business],
          scene: "A supplier sends the wrong detail on an upcoming order.",
          who: "Your supplier.",
          goal: "Correct the order detail calmly in one message or call.",
          c: "Did you raise it right away instead of hoping it fixes itself?",
          cl: "Did you state what was wrong and what you need in one sentence?",
          p: "What was their first reaction when you flagged it?",
          w: "Did you keep the tone calm and solution-focused?"),

        // ───────── DATING ─────────
        t("dating-first-message", .dating, 1, 18...100, "Send the First Message",
          relationships: [.single],
          scene: "You matched with someone on an app.",
          who: "The match.",
          goal: "Send an opener within 10 minutes of matching.",
          c: "How many minutes passed between the match and your message?",
          cl: "Did your opener reference something specific from their profile, or was it generic?",
          p: "What detail from their profile did you mention?",
          w: "Did your message ask them a question, or only state something about you?"),

        t("dating-suggest-place", .dating, 4, 18...100, "Suggest the Place",
          relationships: [.single, .inRelationship],
          scene: "Planning where to meet for coffee or dinner.",
          who: "Your date or partner.",
          goal: "Propose one specific place instead of “wherever you want.”",
          c: "Did you name a specific place, or ask them to choose?",
          cl: "Did you suggest one place, or list several options?",
          p: "Did you pick the place based on something they'd mentioned?",
          w: "Did you check the time/place worked for them, or just state it?"),

        t("dating-name-what-you-felt", .dating, 4, 18...100, "Name What You Felt",
          relationships: [.single, .inRelationship],
          scene: "Time together went really well.",
          who: "Your date or partner.",
          goal: "Tell them directly you enjoyed it, not just “haha yeah, good night.”",
          c: "Did you say it out loud, or only text it afterward?",
          cl: "What exact words did you use to say you enjoyed it?",
          p: "What's one specific thing from the hangout you mentioned enjoying?",
          w: "Did you ask if they felt the same, or only state your own feeling?"),

        t("dating-partner-appreciation", .dating, 1, 18...100, "Share One Real Appreciation",
          relationships: [.inRelationship],
          scene: "An ordinary moment with your partner today.",
          who: "Your partner.",
          goal: "Name one specific thing they did this week that you appreciated.",
          c: "Did you say it out loud in the moment, or save it for later?",
          cl: "Did you name the exact thing they did instead of just saying 'thanks for everything'?",
          p: "How did your partner react right after you said it?",
          w: "Did you ask how their week has been going too?"),

        t("dating-exclusivity", .dating, 8, 20...100, "Ask the Exclusivity Question",
          relationships: [.single],
          scene: "A few dates in with someone new.",
          who: "The person you're seeing.",
          goal: "Ask directly where things stand.",
          c: "Did you ask directly, or hint and wait for them to bring it up?",
          cl: "Did you ask in one direct sentence, or build up to it over several?",
          p: "How did they react in the moment?",
          w: "Did you share your own feelings first, or only ask about theirs?"),

        t("dating-end-it", .dating, 13, 20...100, "End It Clearly",
          relationships: [.single],
          scene: "A few dates in, and it isn't working.",
          who: "The person you're seeing.",
          goal: "Say it's over directly rather than going quiet.",
          c: "Did you say it was over in words, or let the conversation trail off?",
          cl: "Did you say it in one clear sentence?",
          p: "Did you notice their reaction before you finished speaking?",
          w: "Did you acknowledge the good parts, or only the ending?"),

        // ───────── FRIENDS ─────────
        t("friends-suggest-hangout", .friends, 1, 13...100, "Suggest the Hangout",
          scene: "You want to see a friend but haven't initiated in a while.",
          who: "A friend.",
          goal: "Be the one to suggest plans.",
          c: "Who sent the first message about hanging out — you or them?",
          cl: "Did you suggest a specific day/activity, or keep it open (“we should hang out sometime”)?",
          p: "Did you reference something they'd mentioned wanting to do?",
          w: "Did you ask what they'd want to do, or just state your plan?"),

        t("friends-admit-dont-know", .friends, 1, 13...100, "Admit You Don't Know",
          scene: "A group conversation references something you don't know.",
          who: "A friend group.",
          goal: "Ask instead of nodding along.",
          c: "Did you ask what it meant, or nod and look it up later?",
          cl: "Did you ask directly (“what's that?”), or hint that you were lost?",
          p: "Did you notice who in the group was talking when you asked?",
          w: "Did your question invite them to explain, or did you move past it quickly?"),

        t("friends-say-hurt", .friends, 4, 13...100, "Say You're Hurt",
          scene: "A friend said something that stung.",
          who: "That friend.",
          goal: "Name the specific comment instead of letting it slide.",
          c: "Did you name the specific comment, or describe the feeling in general terms?",
          cl: "Did it take one sentence or several to say what bothered you?",
          p: "Did you notice their reaction as you said it?",
          w: "Did you also say what you valued about the friendship, or only the hurt?"),

        t("friends-turn-down-plan", .friends, 8, 13...100, "Turn Down the Plan",
          scene: "Invited somewhere you don't want to go.",
          who: "A friend group.",
          goal: "Decline without a long excuse.",
          c: "Did you say no directly, or avoid responding until it passed?",
          cl: "How many sentences did your decline take?",
          p: "Did you notice how the group reacted to your decline?",
          w: "Did you suggest an alternative time, or just decline?"),

        t("friends-bring-up-distance", .friends, 13, 16...100, "Bring Up the Distance",
          scene: "A friendship has been quietly fading.",
          who: "That friend.",
          goal: "Name it directly and ask if they want to reconnect.",
          c: "Did you name the distance out loud, or only hint that you'd missed them?",
          cl: "Did you say it in one direct sentence?",
          p: "Did you notice how they responded in the moment?",
          w: "Did you ask if they wanted to reconnect, or just state the observation?"),

        // ───────── FAMILY ─────────
        t("family-share-small", .family, 1, 13...100, "Share Something Small",
          scene: "Family dinner, small talk.",
          who: "A parent or sibling.",
          goal: "Volunteer one real detail about your week, not just “fine.”",
          c: "Did you bring it up yourself, or only answer when asked twice?",
          cl: "What was the one detail you actually shared?",
          p: "Did you notice who was listening when you shared it?",
          w: "Did you ask them something back about their week?"),

        t("family-ask-help", .family, 4, 13...100, "Ask for Help",
          scene: "You need something practical.",
          who: "A family member.",
          goal: "Ask directly instead of hinting.",
          c: "Did you ask directly, or hint and wait for them to offer?",
          cl: "Did you name exactly what you needed?",
          p: "Did you notice their reaction when you asked?",
          w: "Did you thank them specifically, or just accept the help?"),

        t("family-correct-narrative", .family, 8, 13...100, "Correct a Family Narrative",
          scene: "A relative retells an old story about you inaccurately.",
          who: "Extended family.",
          goal: "Gently correct it once.",
          c: "Did you correct it in the moment, or only think about correcting it afterward?",
          cl: "Did you correct it in one sentence, or qualify it several times?",
          p: "What was the relative's reaction when you corrected them?",
          w: "Did you keep it light (a joke, a smile) or was it flat and clinical?"),

        t("family-visit-boundary", .family, 8, 18...100, "Set a Visit Boundary",
          scene: "A relative wants more time or contact than you're ready for.",
          who: "A parent or relative.",
          goal: "State a limit clearly.",
          c: "Did you state the limit yourself, or wait for them to ask first?",
          cl: "Did you state a specific limit, or leave it open-ended?",
          p: "Did you notice their reaction to the boundary?",
          w: "Did you offer an alternative (a call, a shorter visit) alongside the limit?"),

        t("family-unspoken-thing", .family, 13, 18...100, "Bring Up the Unspoken Thing",
          scene: "There's a topic the family avoids.",
          who: "The relevant family member.",
          goal: "Name it in one sentence, even if it doesn't resolve.",
          c: "Did you name the topic directly, or talk around it?",
          cl: "Did it take one sentence, or did you circle it several times before landing on it?",
          p: "What was their first reaction when you named it?",
          w: "Did you leave room for their side, or only state your own?"),
    ]
}

// File-private builder to keep the table above readable.
fileprivate func t(_ id: String, _ category: QuestCategory, _ tierLow: Int, _ ages: ClosedRange<Int>,
                   _ title: String,
                   stages: Set<LifeStage> = [],
                   relationships: Set<RelationshipStatus> = [],
                   scene: String, who: String, goal: String,
                   c: String, cl: String, p: String, w: String) -> MissionTemplate {
    MissionTemplate(id: id, category: category, tierLow: tierLow, ageRange: ages,
                    lifeStages: stages, relationships: relationships,
                    title: title, scene: scene, who: who, goal: goal,
                    followUps: [.courage: c, .clarity: cl, .presence: p, .warmth: w])
}

