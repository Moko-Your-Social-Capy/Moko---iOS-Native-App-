//
//  DynamicParameterAnalysisStore.swift
//  Moko
//
//  Manages dynamic AFM-generated parameter analyses for Courage, Clarity, Presence,
//  and Warmth. Caches results in UserDefaults and updates reactively whenever
//  new scores or debriefs are recorded.
//

import Foundation
import SwiftUI
import OSLog

@MainActor
@Observable
final class DynamicParameterAnalysisStore {
    static let shared = DynamicParameterAnalysisStore()

    // Cached analysis text keyed by Stat.
    var cachedAnalysis: [Stat: String] = [:]
    
    // Tracks the hash of scores last analyzed by AFM to prevent redundant calls.
    private var lastAnalyzedScoreHash: String = ""

    private let defaults = UserDefaults.standard
    private let keyPrefix = "moko.dynamic.analysis."
    private let lastHashKey = "moko.dynamic.analysis.lastHash"
    private let observationsKey = "moko.dynamic.analysis.observations"

    /// What the user did in recent debriefs (newest last), tagged with the skills each one showed,
    /// as "courage,clarity|Said no in two sentences." The write-up only mentions an event under its own skill.
    private(set) var recentObservations: [String] = []

    init() {
        loadFromCache()
    }

    /// Loads persisted analysis text from UserDefaults.
    private func loadFromCache() {
        for stat in Stat.allCases {
            if let saved = defaults.string(forKey: keyPrefix + stat.rawValue), !saved.isEmpty {
                cachedAnalysis[stat] = saved
            }
        }
        lastAnalyzedScoreHash = defaults.string(forKey: lastHashKey) ?? ""
        recentObservations = defaults.stringArray(forKey: observationsKey) ?? []
    }

    /// Keeps one short note about what the user did in a debrief and the skills it showed (last 8 kept).
    func remember(_ observation: String, skills: [Stat]) {
        let trimmed = observation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !skills.isEmpty else { return }
        let entry = skills.map(\.rawValue).joined(separator: ",") + "|" + trimmed
        recentObservations = Array((recentObservations + [entry]).suffix(8))
        defaults.set(recentObservations, forKey: observationsKey)
    }

    /// Returns the AFM-generated analysis for a stat, or a dynamic score-tailored fallback.
    func analysis(for stat: Stat, score: Double?, band: Band?) -> String {
        if let current = cachedAnalysis[stat], !current.isEmpty {
            return current
        }
        guard let score, let band else {
            return "Complete a debrief where this skill shows up to unlock personalized insights."
        }
        return dynamicFallback(for: stat, score: score, band: band)
    }

    /// Refreshes the AFM parameter analyses if scores have changed or no analysis exists yet.
    func refreshAnalysisIfNeeded(courage: Double?, clarity: Double?, presence: Double?, warmth: Double?) async {
        let keyPart: (Double?) -> String = { $0.map { String(Int($0.rounded())) } ?? "none" }
        // A new debrief note also counts as a change, so the write-up can mention it.
        let currentHash = "\(keyPart(courage))-\(keyPart(clarity))-\(keyPart(presence))-\(keyPart(warmth))-\(recentObservations.last ?? "")"
        guard currentHash != lastAnalyzedScoreHash || cachedAnalysis.count < 4 else { return }

        guard AFM.isAvailable else {
            populateDynamicFallbacks(courage: courage, clarity: clarity, presence: presence, warmth: warmth)
            return
        }

        do {
            let report = try await AFM.generate(
                ParametersAnalysisReport.self,
                instructions: DebriefPrompts.insightsReportInstructions,
                prompt: DebriefPrompts.insightsReportPrompt(
                    courage: courage,
                    clarity: clarity,
                    presence: presence,
                    warmth: warmth,
                    recentHighlights: recentObservations
                ),
                temperature: 0.4,
                // Nobody is waiting on this card, so a live debrief goes first.
                priority: .background
            )

            let cText = report.courageAnalysis.trimmingCharacters(in: .whitespacesAndNewlines)
            let clText = report.clarityAnalysis.trimmingCharacters(in: .whitespacesAndNewlines)
            let pText = report.presenceAnalysis.trimmingCharacters(in: .whitespacesAndNewlines)
            let wText = report.warmthAnalysis.trimmingCharacters(in: .whitespacesAndNewlines)

            if !cText.isEmpty { updateStat(.courage, text: cText) }
            if !clText.isEmpty { updateStat(.clarity, text: clText) }
            if !pText.isEmpty { updateStat(.presence, text: pText) }
            if !wText.isEmpty { updateStat(.warmth, text: wText) }

            lastAnalyzedScoreHash = currentHash
            defaults.set(currentHash, forKey: lastHashKey)
        } catch {
            Logger.afm.warning("Dynamic parameter analysis generation skipped: \(error.localizedDescription)")
            if cachedAnalysis.isEmpty {
                populateDynamicFallbacks(courage: courage, clarity: clarity, presence: presence, warmth: warmth)
            }
        }
    }

    /// Updates one stat in memory and persists to UserDefaults.
    private func updateStat(_ stat: Stat, text: String) {
        cachedAnalysis[stat] = text
        defaults.set(text, forKey: keyPrefix + stat.rawValue)
    }

    /// Generates dynamic score-tailored fallback text when AFM is unavailable.
    private func populateDynamicFallbacks(courage: Double?, clarity: Double?, presence: Double?, warmth: Double?) {
        let statsWithScores: [(Stat, Double?)] = [
            (.courage, courage),
            (.clarity, clarity),
            (.presence, presence),
            (.warmth, warmth)
        ]
        for (stat, score) in statsWithScores {
            guard let score else { continue }
            let band = Band(score: Int(score.rounded()))
            updateStat(stat, text: dynamicFallback(for: stat, score: score, band: band))
        }
    }

    /// Dynamic score-tailored copy that references the actual score level.
    private func dynamicFallback(for stat: Stat, score: Double, band: Band) -> String {
        let rounded = Int(score.rounded())
        switch stat {
        case .courage:
            switch band {
            case .strength:
                return "At \(rounded)%, you consistently step forward into unfamiliar moments. Keep building momentum by speaking first."
            case .steady:
                return "Holding steady at \(rounded)%. Taking initiative just a few seconds earlier will help carry your confidence into high-stakes moments."
            case .growth:
                return "Currently at \(rounded)%. Starting an interaction can feel daunting—try taking one small initial step like a brief greeting."
            }
        case .clarity:
            switch band {
            case .strength:
                return "With a solid \(rounded)%, you communicate directly and concisely. Continue trusting your core message without over-qualifying."
            case .steady:
                return "Scoring \(rounded)%. Leading with your main point before offering context will make your delivery even sharper."
            case .growth:
                return "At \(rounded)%. Practicing a single, clear sentence without over-explaining is an effective way to strengthen your voice."
            }
        case .presence:
            switch band {
            case .strength:
                return "Remarkable focus at \(rounded)%. Tuning into concrete details of the other person keeps your interactions effortless."
            case .steady:
                return "Grounded at \(rounded)%. When you notice yourself rehearsing what to say next, anchoring on the other person's voice brings you right back."
            case .growth:
                return "Currently \(rounded)%. Replaying moments in your head is natural; focusing on one physical detail around you helps stay present."
            }
        case .warmth:
            switch band {
            case .strength:
                return "Vibrant warmth at \(rounded)%. Your curiosity and openness make others feel immediately valued and comfortable."
            case .steady:
                return "At \(rounded)%, you bring welcoming energy. Adding an authentic follow-up question deepens casual chats into genuine connection."
            case .growth:
                return "At \(rounded)%. Sharing one small genuine detail with someone you trust is a gentle way to cultivate openness."
            }
        }
    }
}
