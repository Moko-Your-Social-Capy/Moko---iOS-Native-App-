//
//  UserPersona.swift
//  Moko
//
//  Who the user is right now: study, job or business, and single or not.
//  Saved in UserDefaults, so quests and the debrief can fit the user's real life.
//

import Foundation

/// What fills the user's days.
enum LifeStage: String, CaseIterable, Identifiable, Codable, Sendable {
    case college
    case job
    case business
    case preferNotToSay

    var id: String { rawValue }

    // The name shown on the onboarding card.
    var title: String {
        switch self {
        case .college: return "College"
        case .job: return "Job"
        case .business: return "Business"
        case .preferNotToSay: return "Prefer not to say"
        }
    }

    // One short line under the name.
    var detail: String {
        switch self {
        case .college: return "Classes, classmates and campus life."
        case .job: return "A team, a manager and work days."
        case .business: return "Your own customers and partners."
        case .preferNotToSay: return "Moko keeps quests general."
        }
    }

    // A small picture for the card.
    var symbol: String {
        switch self {
        case .college: return "graduationcap.fill"
        case .job: return "briefcase.fill"
        case .business: return "storefront.fill"
        case .preferNotToSay: return "questionmark.circle.fill"
        }
    }

    // Words that tell the model who the user meets each day.
    var promptWord: String {
        switch self {
        case .college: return "a college student (classmates, friends, teachers)"
        case .job: return "employed (coworkers, a manager, clients)"
        case .business: return "a business owner (customers, partners, suppliers)"
        case .preferNotToSay: return ""
        }
    }
}

/// The user's relationship answer.
enum RelationshipStatus: String, CaseIterable, Identifiable, Codable, Sendable {
    case single
    case inRelationship
    case preferNotToSay

    var id: String { rawValue }

    // The name shown on the onboarding card.
    var title: String {
        switch self {
        case .single: return "Single"
        case .inRelationship: return "In a relationship"
        case .preferNotToSay: return "Prefer not to say"
        }
    }

    // One short line under the name.
    var detail: String {
        switch self {
        case .single: return "Dates, new people and friends."
        case .inRelationship: return "A partner and time together."
        case .preferNotToSay: return "Moko keeps quests general."
        }
    }

    // A small picture for the card.
    var symbol: String {
        switch self {
        case .single: return "person.fill"
        case .inRelationship: return "heart.fill"
        case .preferNotToSay: return "questionmark.circle.fill"
        }
    }

    // Words that tell the model how close relationships are.
    var promptWord: String {
        switch self {
        case .single: return "single (dates and new people are open)"
        case .inRelationship: return "in a relationship (they have a partner)"
        case .preferNotToSay: return ""
        }
    }
}

/// All the profile facts that quests and the debrief should respect.
struct UserPersona: Sendable, Equatable {
    var name: String = ""
    var age: Int = 0
    var lifeStage: LifeStage?
    var relationship: RelationshipStatus?

    // The saved keys, shared with onboarding and the profile screen.
    static let nameKey = "userName"
    static let ageKey = "userAge"
    static let lifeStageKey = "userLifeStage"
    static let relationshipKey = "userRelationship"

    /// Reads the saved persona from UserDefaults.
    static var current: UserPersona {
        let defaults = UserDefaults.standard
        return UserPersona(
            name: defaults.string(forKey: nameKey) ?? "",
            age: defaults.integer(forKey: ageKey),
            lifeStage: defaults.string(forKey: lifeStageKey).flatMap(LifeStage.init(rawValue:)),
            relationship: defaults.string(forKey: relationshipKey).flatMap(RelationshipStatus.init(rawValue:))
        )
    }

    /// One line for prompts, like "Age 22; a college student; single." Empty when nothing is known.
    var promptSummary: String {
        var parts: [String] = []
        if age > 0 { parts.append("Age \(age)") }
        if let word = lifeStage?.promptWord, !word.isEmpty { parts.append(word) }
        if let word = relationship?.promptWord, !word.isEmpty { parts.append(word) }
        return parts.joined(separator: "; ")
    }

    /// A small wording hint so Moko's tone fits the user's stage of life.
    var toneNote: String {
        switch lifeStage {
        case .college: return "lighter and peer-like"
        case .job: return "steady and practical"
        case .business: return "brief and direct"
        case .preferNotToSay, .none: return ""
        }
    }

    /// Tells the model how to pick people and places for this user.
    var settingHint: String {
        var tips: [String] = []
        if isMinor {
            tips.append("keep every moment teen-safe and ordinary (school, friends, family)")
        }
        if let stage = lifeStage {
            switch stage {
            case .college: tips.append("use classmates, roommates, a professor, a study group or campus moments")
            case .job: tips.append("use coworkers, a manager, a teammate or a workplace moment")
            case .business: tips.append("use customers, clients, suppliers or a business moment")
            case .preferNotToSay: break
            }
        }
        if let relationship {
            switch relationship {
            case .single:
                tips.append(isMinor ? "focus on friends and family, never dating apps or a partner"
                                    : "dating moments can be a first message, a new person or an early date — never an established partner")
            case .inRelationship:
                tips.append("dating moments are with their partner, never dating apps or matching with strangers")
            case .preferNotToSay:
                break
            }
        }
        return tips.joined(separator: "; ")
    }

    // MARK: - Strict profile & age rules

    /// True when the user's saved age is under 18.
    var isMinor: Bool { age > 0 && age < 18 }

    /// Plain-word age bracket so prompts fit the user's real stage of life.
    var ageGroup: String {
        guard age > 0 else { return "" }
        switch age {
        case ...17: return "teen (under 18)"
        case 18...22: return "college-age young adult (18-22)"
        case 23...28: return "young adult in their twenties (23-28)"
        case 29...44: return "adult (29-44)"
        default: return "older adult (45+)"
        }
    }

    /// Life areas allowed for daily missions and automatic quest seeding.
    var allowedDailyCategories: [QuestCategory] {
        var categories: [QuestCategory] = [.friends, .family]
        // Include `.work` only when we have matching templates for that stage.
        switch lifeStage {
        case .college, .job, .business:
            categories.insert(.work, at: 0)
        case .preferNotToSay, .none:
            break
        }
        // Only adults get automatic dating missions; minors stay on school/friends/family.
        if !isMinor {
            categories.append(.dating)
        }
        return categories
    }

    /// Terms that contradict this user's life stage, relationship status or age.
    /// Used by plain-Swift validators to block mismatched missions and cards.
    var forbiddenTerms: [String] {
        var terms: [String] = []

        switch lifeStage {
        case .college:
            terms += [
                "manager", "boss", "coworker", "coworkers", "office", "new job",
                "workplace", "stand-up", "standup", "team meeting", "work meeting",
                "extra work", "shift swap", "friday shift", "saturday shift", "rota",
                "raise", "salary", "promotion", "performance review", "client", "clients",
                "supplier", "hr"
            ]
        case .job:
            terms += [
                "classmate", "classmates", "professor", "lecture", "seminar",
                "dorm", "hostel", "campus", "homework", "exam", "semester", "study group",
                "group project"
            ]
        case .business:
            terms += [
                "manager", "boss", "new job", "promotion", "salary", "raise",
                "performance review", "classmate", "classmates", "professor",
                "lecture", "dorm", "hostel", "campus", "homework", "exam", "semester"
            ]
        case .preferNotToSay, .none:
            break
        }

        switch relationship {
        case .single:
            terms += [
                "your partner", "my partner", "their partner", "boyfriend", "girlfriend",
                "husband", "wife", "spouse", "fiance", "fiancé", "anniversary", "marriage",
                "exclusivity", "end it clearly", "break up", "breakup", "date night"
            ]
        case .inRelationship:
            terms += [
                "dating app", "matched with", "first message", "the match",
                "tinder", "hinge", "bumble", "ask someone out", "new date", "first date"
            ]
        case .preferNotToSay, .none:
            break
        }

        if isMinor {
            terms += [
                "dating app", "matched with", "the match", "exclusivity", "end it clearly",
                "manager", "boss", "coworker", "coworkers", "new job", "office",
                "bar", "pub", "nightclub", "cocktail", "wine", "beer", "alcohol", "drunk",
                "boyfriend", "girlfriend", "husband", "wife", "spouse", "marriage"
            ]
        }

        // Preserve order while removing duplicates.
        var seen: Set<String> = []
        return terms.filter { seen.insert($0).inserted }
    }

    /// Strict rule block injected into AFM prompts so roles and settings never mismatch.
    var strictRules: String {
        var rules: [String] = []
        if age > 0 {
            rules.append("User is age \(age) (\(ageGroup)). Keep the setting, language and stakes natural for someone aged \(age).")
        }
        if isMinor {
            rules.append("MINOR SAFETY: User is under 18. Never write dating apps, romantic exclusivity, office/manager jobs, bars, pubs or alcohol.")
        }
        switch lifeStage {
        case .college:
            rules.append("LIFE STAGE = COLLEGE STUDENT: Use only campus, class, lab, seminar, study group, group project, dorm/hostel, professor, TA, roommate, classmate, friend or family settings. NEVER use manager, boss, coworker, office, team meeting, shift, rota, salary, raise, client, supplier or new job.")
        case .job:
            rules.append("LIFE STAGE = JOB: Use only workplace, coworker, teammate, manager, client, stand-up, friend, dating or family settings. NEVER use college, campus, classmate, professor, lecture, dorm, hostel or group project.")
        case .business:
            rules.append("LIFE STAGE = BUSINESS OWNER: Use only customer, client, supplier, business partner, friend, dating or family settings. NEVER use manager, boss, promotion, new job, classmate, professor or campus.")
        case .preferNotToSay, .none:
            break
        }
        switch relationship {
        case .single:
            rules.append("RELATIONSHIP = SINGLE: NEVER assume they have a boyfriend, girlfriend, spouse, committed partner, anniversary or exclusivity talk. For dating, only low-stakes new-person/early-interest moments are allowed (or friends/family if under 18).")
        case .inRelationship:
            rules.append("RELATIONSHIP = IN A RELATIONSHIP: For dating, write moments with their partner. NEVER write dating-app matches, sending a first message to a stranger, or asking someone new out.")
        case .preferNotToSay, .none:
            break
        }
        return rules.joined(separator: "\n- ")
    }

    /// Returns the first forbidden term found in `text`, or nil when the text fits the user.
    func violatedTerm(in text: String) -> String? {
        let lowered = text.lowercased()
        let wordTokens = Set(
            lowered.split(whereSeparator: { !$0.isLetter && $0 != "-" && $0 != "'" }).map(String.init)
        )
        for term in forbiddenTerms {
            if term.contains(" ") {
                if lowered.contains(term) { return term }
            } else if wordTokens.contains(term) {
                return term
            }
        }
        return nil
    }
}
