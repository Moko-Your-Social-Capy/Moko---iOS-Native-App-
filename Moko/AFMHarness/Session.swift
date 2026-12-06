// Mirrors DebriefSession's flow (opening, 3 follow-ups, one redirect per question) using DebriefBrain.
import Foundation

struct Scenario {
    var name: String
    var templateID: String
    var title: String? = nil
    var scene: String? = nil
    var who: String? = nil
    var goal: String? = nil
    var userName = "Leo"
    var replies: [String]
}

@MainActor
func runDebrief(_ s: Scenario) async {
    let t = MissionBank.template(id: s.templateID)!
    let ctx = AFMDebriefContext(title: s.title ?? t.title, scene: s.scene ?? t.scene, who: s.who ?? t.who,
                                goal: s.goal ?? t.goal, template: t, userName: s.userName)
    print("\n================ \(s.name) — \(ctx.title)")
    var replies = s.replies[...]
    var turns: [DebriefTurn] = []
    var perTurn: [[Stat: Int]] = []
    var confidences: [Int] = []
    var observations: [String] = []
    var asked: [Stat] = []
    var skipped = false
    var answered: Set<Stat> = []
    let clock = ContinuousClock()

    func timed<T>(_ label: String, _ f: () async throws -> T) async -> T? {
        let start = clock.now
        do {
            let v = try await f()
            let secs = Double(start.duration(to: clock.now).components.attoseconds) / 1e18 + Double(start.duration(to: clock.now).components.seconds)
            print("   ⏱ \(label) " + String(format: "%.1fs", secs))
            return v
        } catch {
            print("   ⚠️ \(label) FAILED: \(error)")
            return nil
        }
    }

    var coachLine = DebriefBrain.opening(context: ctx)
    print("MOKO: \(coachLine)")
    var focus: Stat? = nil
    var questionNumber = 0
    var redirected = false

    while let reply = replies.popFirst() {
        print("USER: \(reply)")
        let question = coachLine, currentFocus = focus, known = observations
        let r: TurnReading
        let readStart = clock.now
        do {
            r = try await DebriefBrain.read(answer: reply, question: question, focus: currentFocus, context: ctx, earlier: known, missionSkipped: skipped)
            print("   ⏱ read \(readStart.duration(to: clock.now))")
        } catch { print("   ⚠️ read FAILED: \(error)"); break }
        turns.append(DebriefTurn(coach: coachLine, user: reply))
        print("   📖 kind=\(r.kind) scores=\(r.scores.map { "\($0.key.rawValue):\($0.value)" }.sorted()) conf=\(r.confidence)")
        print("   📝 obs=\(r.observation) | note=\(r.note)")
        if r.isOffTrack && !redirected {
            redirected = true
            coachLine = await timed("redirect") { try await DebriefBrain.redirect(context: ctx, turns: turns, kind: r.kind) } ?? "(fallback redirect)"
            print("MOKO: \(coachLine)")
            continue
        }
        if !r.isOffTrack {
            perTurn.append(r.scores); confidences.append(r.confidence)
            if !r.observation.isEmpty { observations.append(r.observation) }
            if focus == nil && r.kind == .didNotDoIt { skipped = true }
            answered.formUnion(r.answered)
            print("   ✅ answered=\(answered.map(\.rawValue).sorted())")
        }
        if questionNumber < 3 {
            questionNumber += 1; redirected = false
            var evidence: [Stat: [Int]] = [:]
            for p in perTurn { for (k, v) in p { evidence[k, default: []].append(v) } }
            let next = DebriefBrain.nextFocus(asked: asked, evidence: evidence, answered: skipped ? [] : answered)
            asked.append(next); focus = next
            print("   — Question \(questionNumber) of 3 → \(next.rawValue)")
            let lastFocus = currentFocus
            let lastScore = perTurn.last?[lastFocus ?? .courage]
            coachLine = DebriefBrain.nextMessage(context: ctx, lastAnswer: reply, lastFocus: lastFocus, lastScore: lastScore,
                                                 target: next, missionSkipped: skipped, skippedJustNow: skipped && lastFocus == nil,
                                                 alreadySaid: turns.map(\.coach).joined(separator: " "))
            print("MOKO: \(coachLine)")
        } else {
            let closing = await timed("closing") { try await DebriefBrain.closing(context: ctx, turns: turns, observations: observations, missionSkipped: skipped) } ?? "(fallback closing)"
            print("MOKO: \(closing)")
            print("   🏁 final=\(DebriefBrain.finalScores(perTurn: perTurn, confidences: confidences).map { "\($0.key.rawValue):\($0.value)" }.sorted())")
            return
        }
    }
    print("   (ran out of scripted replies)")
}
