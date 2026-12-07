//
//  SimulationSituation.swift
//  Moko
//
//  The eleven illustrated practice situations for the Simulate tab,
//  plus a smart matcher for quests opened from the library.
//

import Foundation
import SwiftUI

/// Groups situations so users can filter the Simulate tab by setting.
enum SimulationGroup: String, CaseIterable, Identifiable, Hashable {
    case daily = "Daily"
    case workAndStudy = "Work & Study"
    case home = "Home"
    case outdoors = "Outdoors"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .daily: "cup.and.saucer.fill"
        case .workAndStudy: "laptopcomputer"
        case .home: "house.fill"
        case .outdoors: "leaf.fill"
        }
    }
}

/// Which illustrated capybara backdrop to draw behind the practice card.
enum SimulationSituationKind: String, CaseIterable, Identifiable, Hashable {
    case coffeeShop
    case studyDesk
    case officeChat
    case cafeTable
    case parkTrail
    case kitchen
    case livingRoom
    case meadowPicnic
    case bookshop
    case marketCounter
    case frontDesk

    var id: String { rawValue }
}

/// One spoken turn in a simulation scene (prompt + two quick suggestions).
struct PracticeBeat: Identifiable, Hashable {
    let id: String
    let label: String
    let line: String
    let suggestions: [String]

    init(id: String? = nil, label: String, line: String, suggestions: [String]) {
        self.id = id ?? label
        self.label = label
        self.line = line
        self.suggestions = suggestions
    }
}

/// A complete illustrated practice scene with character, dialogue and hints.
struct SimulationSituation: Identifiable, Hashable {
    let id: String
    let kind: SimulationSituationKind
    let locationTitle: String
    let questTitle: String
    let speakerRole: String
    let difficultyLabel: String
    let group: SimulationGroup
    let durationLabel: String
    let goal: String
    let mood: MokoMood
    let beats: [PracticeBeat]

    /// How much challenge this scene asks for, used by "Try harder".
    var difficultyRank: Int {
        switch difficultyLabel {
        case "Easy": return 0
        case "Medium": return 1
        default: return 2
        }
    }

    /// A slightly harder scene in the same setting, when one exists.
    var harderSibling: SimulationSituation? {
        SimulationSituation.all
            .filter { $0.id != id && $0.group == group && $0.difficultyRank > difficultyRank }
            .min { $0.difficultyRank < $1.difficultyRank }
    }

    /// The tint color behind the difficulty pill.
    var badgeFill: Color {
        switch difficultyLabel {
        case "Easy": Color(red: 0.84, green: 0.94, blue: 0.88)
        case "Medium": Color(red: 1.0, green: 0.94, blue: 0.78)
        default: Color(red: 0.99, green: 0.87, blue: 0.84)
        }
    }

    /// The ink color inside the difficulty pill.
    var badgeInk: Color {
        switch difficultyLabel {
        case "Easy": Color(red: 0.11, green: 0.36, blue: 0.25)
        case "Medium": Color(red: 0.55, green: 0.36, blue: 0.05)
        default: Color(red: 0.58, green: 0.19, blue: 0.14)
        }
    }
}

extension SimulationSituation {
    /// All eleven illustrated situations shown in the Simulate tab.
    static let all: [SimulationSituation] = [
        SimulationSituation(
            id: "coffeeShop",
            kind: .coffeeShop,
            locationTitle: "Coffee Shop",
            questTitle: "Order a drink and add a friendly greeting",
            speakerRole: "Barista",
            difficultyLabel: "Easy",
            group: .daily,
            durationLabel: "2 min",
            goal: "Order calmly and share one warm hello.",
            mood: .wave,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Hey there! What can I get started for you today?",
                    suggestions: [
                        "Hi! Could I get an iced oat latte, please?",
                        "Hey, how's your morning going? One cappuccino please."
                    ]
                ),
                PracticeBeat(
                    label: "Clarify",
                    line: "Sure thing! Did you want that hot or iced, and any size preference?",
                    suggestions: [
                        "Iced, medium size would be great.",
                        "Hot please, whatever your regular size is."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Got it! It'll be ready at the end of the bar in just a moment.",
                    suggestions: [
                        "Thank you so much, appreciate it!",
                        "Sounds good, thanks!"
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "Here's your drink! Have a really nice rest of your day.",
                    suggestions: [
                        "Thanks! You have a great day too.",
                        "Appreciate it, see you next time!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "studyDesk",
            kind: .studyDesk,
            locationTitle: "Study Desk",
            questTitle: "Ask a classmate to review notes together",
            speakerRole: "Classmate",
            difficultyLabel: "Easy",
            group: .workAndStudy,
            durationLabel: "2 min",
            goal: "Ask for a quick study check-in without overthinking.",
            mood: .curious,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Oh hey! I'm just wrapping up the notes from today's lecture.",
                    suggestions: [
                        "Hey! Mind if I ask you about one part?",
                        "Hi! How did you find today's topic?"
                    ]
                ),
                PracticeBeat(
                    label: "Ask",
                    line: "Of course, go ahead! Which section were you looking at?",
                    suggestions: [
                        "Could we compare notes on the second part?",
                        "I missed the middle bit — could I check yours?"
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Totally! Want to grab a quick five minutes after this to go over it?",
                    suggestions: [
                        "Yes, that would really help. Thank you!",
                        "That sounds great, let's do it."
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "Sweet, let's meet right here at 4:00 then.",
                    suggestions: [
                        "Perfect, see you at 4!",
                        "Thanks again, see you soon."
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "officeChat",
            kind: .officeChat,
            locationTitle: "Office Chat",
            questTitle: "Speak up and share an update in a meeting",
            speakerRole: "Teammate",
            difficultyLabel: "Medium",
            group: .workAndStudy,
            durationLabel: "3 min",
            goal: "Share one clear point calmly in a work check-in.",
            mood: .listening,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Morning! Ready to share what you've been working on this week?",
                    suggestions: [
                        "Morning! Yes, I have a quick update to share.",
                        "Hey! Sure, I can start with my part."
                    ]
                ),
                PracticeBeat(
                    label: "Share",
                    line: "Great — what's the main thing you want the team to know?",
                    suggestions: [
                        "The draft is ready, and I need feedback on one section.",
                        "We're on track, though I'd suggest pushing one deadline."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "That's a really helpful point. Should we look at it right after this call?",
                    suggestions: [
                        "Yes, five minutes after this works well for me.",
                        "Sounds good, I'll send the link right away."
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "Awesome, thanks for flagging that early!",
                    suggestions: [
                        "Happy to help! Talk in a bit.",
                        "Thanks everyone, appreciate it."
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "cafeTable",
            kind: .cafeTable,
            locationTitle: "Cafe Table",
            questTitle: "Name what you felt during a catch-up",
            speakerRole: "Friend",
            difficultyLabel: "Medium",
            group: .daily,
            durationLabel: "3 min",
            goal: "Be honest and gentle about how your week felt.",
            mood: .wave,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "I'm so glad we finally sat down for coffee! How have you really been?",
                    suggestions: [
                        "It's so good to see you. Honestly, it's been a busy week.",
                        "I'm glad we made time too. I've been feeling a bit stretched."
                    ]
                ),
                PracticeBeat(
                    label: "Share",
                    line: "Thanks for telling me. What's been weighing on you most lately?",
                    suggestions: [
                        "I said yes to too many things and felt overwhelmed.",
                        "I've been nervous about a big conversation coming up."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "That makes total sense. What would help take a little pressure off?",
                    suggestions: [
                        "Just talking it through out loud already helps.",
                        "Having one quiet evening to reset this weekend."
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "I'm always glad when you tell me honestly. Let's do this again soon.",
                    suggestions: [
                        "Thank you for listening, it means a lot.",
                        "Definitely, let's put next week on the calendar."
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "parkTrail",
            kind: .parkTrail,
            locationTitle: "Park Walk",
            questTitle: "Say hello to someone passing on a walk",
            speakerRole: "Neighbor",
            difficultyLabel: "Easy",
            group: .outdoors,
            durationLabel: "2 min",
            goal: "Offer a relaxed greeting and a short smile.",
            mood: .cheer,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Good morning! Lovely weather out on the trail today, isn't it?",
                    suggestions: [
                        "Morning! Yes, it's really peaceful out here.",
                        "Hi there! Perfect morning for a walk."
                    ]
                ),
                PracticeBeat(
                    label: "Chat",
                    line: "Sure is. Do you come out for a walk here often?",
                    suggestions: [
                        "Trying to make it a daily habit this week!",
                        "Sometimes in the mornings when it's quiet."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Good for you! It really clears your head before the day starts.",
                    suggestions: [
                        "It really does. Enjoy the rest of your walk!",
                        "Totally agree. Nice running into you!"
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "You too! Have a wonderful day ahead.",
                    suggestions: [
                        "Thank you, take care!",
                        "See you around!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "kitchen",
            kind: .kitchen,
            locationTitle: "Kitchen",
            questTitle: "Set a calm boundary about shared chores",
            speakerRole: "Roommate",
            difficultyLabel: "Medium",
            group: .home,
            durationLabel: "3 min",
            goal: "Ask for what you need kindly without tension.",
            mood: .listening,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Hey! Making tea — did you want a cup while the kettle's on?",
                    suggestions: [
                        "Oh yes please! Also, do you have a quick minute to chat?",
                        "That'd be great, thanks! Quick question about the kitchen."
                    ]
                ),
                PracticeBeat(
                    label: "Ask",
                    line: "Sure, what's up? Everything okay?",
                    suggestions: [
                        "Could we try clearing the sink before bed on weeknights?",
                        "It helps me cook smoothly if we swap dish days."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Oh, fair enough! I didn't realize that was getting in the way.",
                    suggestions: [
                        "Thanks for understanding, I appreciate it.",
                        "No worries at all — glad we're on the same page."
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "Easy fix! Here's your mug.",
                    suggestions: [
                        "Thank you! Have a chill night.",
                        "Thanks for the tea!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "livingRoom",
            kind: .livingRoom,
            locationTitle: "Living Room",
            questTitle: "Turn down a plan politely with family",
            speakerRole: "Family Member",
            difficultyLabel: "Medium",
            group: .home,
            durationLabel: "3 min",
            goal: "Say no clearly while keeping the warmth.",
            mood: .curious,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Hey! Are you free to come over for dinner with everyone this Sunday?",
                    suggestions: [
                        "Thanks for inviting me! I actually need a quiet day this Sunday.",
                        "I'd love to see everyone, though I can't make this Sunday."
                    ]
                ),
                PracticeBeat(
                    label: "Hold",
                    line: "Aw, really? Even just for an hour or two?",
                    suggestions: [
                        "I'm recharging this weekend, so I'm going to sit this one out.",
                        "I want to protect my rest this Sunday, but let's pick next week."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Okay, I get it — we've all had a long week. How about next Saturday?",
                    suggestions: [
                        "Next Saturday sounds lovely. I'll bring dessert!",
                        "Yes! Next Saturday works great for me."
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "Deal! Rest up and we'll see you then.",
                    suggestions: [
                        "Thanks for understanding, love you!",
                        "Can't wait, talk soon!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "meadowPicnic",
            kind: .meadowPicnic,
            locationTitle: "Meadow Picnic",
            questTitle: "Introduce yourself to someone new",
            speakerRole: "New Friend",
            difficultyLabel: "Easy",
            group: .outdoors,
            durationLabel: "2 min",
            goal: "Start a light conversation and ask one curious question.",
            mood: .cheer,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Hi! Is anyone sitting on this side of the blanket? Nice spot by the lake!",
                    suggestions: [
                        "Not at all, feel free to join! I'm glad I found the shade.",
                        "Hi! Please join us — the breeze is so nice here."
                    ]
                ),
                PracticeBeat(
                    label: "Connect",
                    line: "Thanks! I'm Sam, by the way. How do you know the group?",
                    suggestions: [
                        "Nice to meet you, Sam! I came with a friend from work.",
                        "Hey Sam! It's actually my first time coming to one of these."
                    ]
                ),
                PracticeBeat(
                    label: "Ask",
                    line: "Oh awesome! I've only been to two meetups myself.",
                    suggestions: [
                        "What's been your favorite part so far?",
                        "Have you lived in this area long?"
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "That's fun — want to grab some fruit from the basket?",
                    suggestions: [
                        "Yes please, thanks for sharing!",
                        "Sure, thank you!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "bookshop",
            kind: .bookshop,
            locationTitle: "Bookshop",
            questTitle: "Ask a staff member for a recommendation",
            speakerRole: "Bookseller",
            difficultyLabel: "Easy",
            group: .daily,
            durationLabel: "2 min",
            goal: "Ask a simple question without worrying about bothering someone.",
            mood: .curious,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Hi there! Looking for anything specific today, or just browsing?",
                    suggestions: [
                        "Hi! Could you recommend something cozy and easy to read?",
                        "Hey! I'm looking for a gift book, do you have a favorite?"
                    ]
                ),
                PracticeBeat(
                    label: "Narrow",
                    line: "Ooh, I love picking those out. Fiction or something practical?",
                    suggestions: [
                        "Fiction please — something warm and hopeful.",
                        "Either works, maybe something short!"
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Let me grab one right off this shelf — it's one of our staff picks.",
                    suggestions: [
                        "That looks lovely, thank you for showing me!",
                        "Awesome, I'll check out the back cover!"
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "Anytime! Let me know if you want to see a few more.",
                    suggestions: [
                        "Will do, thanks again!",
                        "Appreciate the help!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "marketCounter",
            kind: .marketCounter,
            locationTitle: "Market",
            questTitle: "Ask to swap or return an item politely",
            speakerRole: "Shopkeeper",
            difficultyLabel: "Medium",
            group: .daily,
            durationLabel: "3 min",
            goal: "Speak up clearly when something isn't quite right.",
            mood: .wave,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Hello! Did you find everything you needed today?",
                    suggestions: [
                        "Hi! Actually, could I swap this for a different size?",
                        "Hello! I picked up the wrong flavor — could I exchange it?"
                    ]
                ),
                PracticeBeat(
                    label: "Explain",
                    line: "Of course! Do you have the receipt or did you grab it just now?",
                    suggestions: [
                        "I just grabbed it a moment ago — it's still sealed.",
                        "Here's my receipt from yesterday, hope that's okay."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "No problem at all, let me ring that exchange through for you.",
                    suggestions: [
                        "Thank you so much, really appreciate how easy that was!",
                        "Thanks for helping with that!"
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "All sorted! Have a lovely rest of your day.",
                    suggestions: [
                        "Thanks, you too!",
                        "Take care!"
                    ]
                )
            ]
        ),
        SimulationSituation(
            id: "frontDesk",
            kind: .frontDesk,
            locationTitle: "Front Desk",
            questTitle: "Check in or ask to reschedule an appointment",
            speakerRole: "Receptionist",
            difficultyLabel: "Hard",
            group: .workAndStudy,
            durationLabel: "3 min",
            goal: "State your request calmly in one clear sentence.",
            mood: .listening,
            beats: [
                PracticeBeat(
                    label: "Greet",
                    line: "Good afternoon! How can I help you at the front desk today?",
                    suggestions: [
                        "Hi! I'm checking in for my 3:00 appointment.",
                        "Hello! Could I move my appointment to later this week?"
                    ]
                ),
                PracticeBeat(
                    label: "Confirm",
                    line: "Sure, let me pull that up. Can I confirm your first name?",
                    suggestions: [
                        "Yes, it's under Alex. Thank you!",
                        "Sure, it's under Sam — afternoon works best if possible."
                    ]
                ),
                PracticeBeat(
                    label: "Respond",
                    line: "Got it! I have Thursday at 4:00 PM open — does that work for you?",
                    suggestions: [
                        "Thursday at 4:00 PM works great, thank you.",
                        "Could we check Friday morning instead, if that's free?"
                    ]
                ),
                PracticeBeat(
                    label: "Close",
                    line: "You're all set. We'll send a confirmation right over.",
                    suggestions: [
                        "Thank you very much for your help!",
                        "Great, have a good afternoon!"
                    ]
                )
            ]
        )
    ]

    /// Maps any quest title/category from the Quest Library to the closest illustrated situation.
    static func matching(questTitle: String, category: QuestCategory? = nil) -> SimulationSituation {
        let lower = questTitle.lowercased()

        if lower.contains("coffee") || lower.contains("drink") || lower.contains("latte") {
            return all.first { $0.kind == .coffeeShop } ?? all[0]
        }
        if lower.contains("date") || lower.contains("message") || lower.contains("ex") || lower.contains("felt") || lower.contains("stand") {
            return all.first { $0.kind == .cafeTable } ?? all[3]
        }
        if lower.contains("boss") || lower.contains("meeting") || lower.contains("raise") || lower.contains("mentor") || lower.contains("work") {
            return all.first { $0.kind == .officeChat } ?? all[2]
        }
        if lower.contains("study") || lower.contains("class") || lower.contains("notes") {
            return all.first { $0.kind == .studyDesk } ?? all[1]
        }
        if lower.contains("mom") || lower.contains("dad") || lower.contains("sibling") || lower.contains("holiday") || lower.contains("relative") || lower.contains("plan") {
            return all.first { $0.kind == .livingRoom } ?? all[6]
        }
        if lower.contains("friend") || lower.contains("hurt") || lower.contains("distance") {
            return all.first { $0.kind == .meadowPicnic } ?? all[7]
        }
        if lower.contains("book") || lower.contains("library") {
            return all.first { $0.kind == .bookshop } ?? all[8]
        }
        if lower.contains("return") || lower.contains("shop") || lower.contains("market") || lower.contains("store") {
            return all.first { $0.kind == .marketCounter } ?? all[9]
        }
        if lower.contains("appointment") || lower.contains("desk") || lower.contains("reception") {
            return all.first { $0.kind == .frontDesk } ?? all[10]
        }

        switch category {
        case .work: return all.first { $0.kind == .officeChat } ?? all[2]
        case .dating: return all.first { $0.kind == .cafeTable } ?? all[3]
        case .friends: return all.first { $0.kind == .meadowPicnic } ?? all[7]
        case .family: return all.first { $0.kind == .livingRoom } ?? all[6]
        case .others, .none: return all.first { $0.kind == .coffeeShop } ?? all[0]
        }
    }
}
