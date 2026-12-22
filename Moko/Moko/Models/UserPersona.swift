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
        if let stage = lifeStage {
            switch stage {
            case .college: tips.append("use classmates, roommates or campus moments")
            case .job: tips.append("use coworkers, a manager or a workplace moment")
            case .business: tips.append("use customers, partners or a workday moment")
            case .preferNotToSay: break
            }
        }
        if let relationship {
            switch relationship {
            case .single: tips.append("dating moments can be a date or a new person")
            case .inRelationship: tips.append("dating moments can be with a partner")
            case .preferNotToSay: break
            }
        }
        return tips.joined(separator: "; ")
    }
}
