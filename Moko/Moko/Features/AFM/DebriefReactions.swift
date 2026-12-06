//
//  DebriefReactions.swift
//  Moko
//
//  What Moko says back before the next question. It builds on the model's READING of the
//  reply (which skill it showed, and how strongly) instead of quoting the user.
//
//  Why not let the model write it: the on-device model either parroted the user ("You said
//  you…"), wrote poetry ("like a pebble in a quiet room"), or graded them ("that shows real
//  openness"). Tested in Moko/AFMHarness; see CHANGELOG 2026-11-28.
//
//  To change Moko's voice, edit the lines below. Each list has a few variants so it never
//  sounds canned; the user's own words pick one, so the same answer always gets the same line.
//

import Foundation

extension DebriefBrain {

    /// How strongly a reply showed the skill it was about.
    enum ReactionLevel {
        case strong, some, little, unknown

        init(score: Int?) {
            switch score {
            case .some(70...): self = .strong
            case .some(45..<70): self = .some
            case .some(1..<45): self = .little
            default: self = .unknown
            }
        }
    }

    /// Lines per skill and level. Plain words, no grades like "that shows clarity",
    /// no guessed feelings, nothing that needs the user's details to make sense.
    private static let lines: [Stat: [ReactionLevel: [String]]] = [
        .courage: [
            .strong: ["Going first like that takes guts.",
                      "Honestly, jumping in is the hardest part.",
                      "Nice — you didn't wait for the perfect moment."],
            .some: ["Nice, you still went for it.",
                    "That counts — the first try is always the hardest."],
            .little: ["That's a tough one to push through, honestly.",
                      "Holding back happens to everyone — trying still counts."],
        ],
        .clarity: [
            .strong: ["Short and clear — love that.",
                      "Nice, no over-explaining at all.",
                      "That's about as clear as it gets."],
            .some: ["Fair — getting it out at all is the main thing.",
                    "Nice, the point still came across."],
            .little: ["Restarting happens to everyone, honestly.",
                      "Totally normal when you're put on the spot."],
        ],
        .presence: [
            .strong: ["Good eye — that's easy to miss in the moment.",
                      "Nice, you were really tuned in to them.",
                      "That's a sharp catch."],
            .some: ["Makes sense — a lot happens at once in moments like that.",
                    "Nice, you caught some of it."],
            .little: ["Honestly, most people are in their own head right then.",
                      "Totally normal — it's hard to notice much while you're figuring out what to say."],
        ],
        .warmth: [
            .strong: ["That's a really considerate touch.",
                      "Love that — it makes it feel two-way.",
                      "Nice, that's the kind of thing people remember."],
            .some: ["Nice, that keeps it friendly.",
                    "Fair — that still comes across as kind."],
            .little: ["Fair, that's an easy one to skip in the moment.",
                      "Makes sense — it's easy to forget when you're focused on the ask."],
        ],
    ]

    /// When the user said the mission didn't happen.
    private static let skippedStory = ["No judgment — skipping one happens to everyone.",
                                       "Fair enough, that one's harder than it sounds."]
    /// Replies after a skipped mission are plans, so Moko reacts to the plan.
    private static let skippedPlan = ["That sounds doable.", "Makes sense — small steps count."]
    /// When the reply didn't show the skill either way.
    private static let neutral = ["Got it —", "Okay —", "Makes sense —", "Right —"]

    /// Moko's reaction to the last reply. `focus` is the skill it was about (nil for the story,
    /// which is read for Courage), `score` the model's score for it, `seed` the user's words.
    static func reaction(focus: Stat?, score: Int?, missionSkipped: Bool, skippedJustNow: Bool,
                         seed: String, alreadySaid: String = "") -> String {
        let options: [String]
        if skippedJustNow {
            options = skippedStory
        } else if missionSkipped {
            options = skippedPlan
        } else {
            let level = ReactionLevel(score: score)
            options = lines[focus ?? .courage]?[level] ?? neutral
        }
        return fresh(options, seed: seed, alreadySaid: alreadySaid)
    }

    /// The seed's pick, or the next option Moko hasn't used in this chat yet.
    static func fresh(_ options: [String], seed: String, alreadySaid: String) -> String {
        let start = pick(seed, options.count)
        for offset in 0..<options.count {
            let option = options[(start + offset) % options.count]
            if !alreadySaid.contains(option) { return option }
        }
        return options[start]
    }

    /// The reaction followed by the next question, flowing like speech:
    /// "Going first like that takes guts. And what was your manager's reaction…?"
    static func message(reaction: String, question: String, seed: String, alreadySaid: String = "") -> String {
        if reaction.hasSuffix("—") {
            return reaction + " " + question.prefix(1).lowercased() + question.dropFirst()
        }
        return reaction + " " + flowing(question, seed: seed, alreadySaid: alreadySaid)
    }
}
