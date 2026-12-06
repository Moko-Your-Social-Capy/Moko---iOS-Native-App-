# Moko — Apple Foundation Models (AFM) layer

Requires iOS 26+ and a device with Apple Intelligence.

## Files

| File | What it holds |
|---|---|
| `MokoMissionBank.swift` | Shared types (`Stat`, `Difficulty`, `MissionTemplate`), the 20-situation Mission Bank with four per-stat follow-up questions, and `closestTemplate` / `ranked` word matching. |
| `MokoAFM.swift` | `AFM.generate` (one request at a time, interactive before background, fresh session per call, retry only on transient faults), `Evidence`, stat anchors, and the custom quest card prompt. |
| `MokoServices.swift` | Onboarding scoring and `QuestCardService` (custom + library cards). |
| `MokoMissionInvention.swift` | Invents fresh daily missions with variety seeds, a Swift validator and an AFM review pass; falls back safely. |
| `DebriefModels.swift` | The debrief's `@Generable` shapes, `AFMDebriefContext` and `DebriefTurn`. |
| `DebriefPrompts.swift` | Every debrief and Insights prompt. |
| `DebriefReactions.swift` | Moko's reactions between questions, per skill and level. |
| `DebriefBrain.swift` / `DebriefBrain+Text.swift` | The debrief's logic in plain `Stat` terms: next skill to ask about, reading a reply, writing messages, final scores, text checks. |
| `AFMDebriefCoach.swift` | Connects `DebriefBrain` to `QuestDebriefScreen` through `DebriefCoaching`. |
| `DailyMissionService.swift` | Guarantees today's Overview mission and saves its briefing. |
| `DynamicParameterAnalysisStore.swift` | The Insights write-up and the recent debrief events it may mention. |

Quest briefings are saved per quest in `Models/QuestBriefStore.swift`, so the quest screen and the debrief describe the same situation.

To tune prompts, run `Moko/AFMHarness/run.sh` on a Mac with Apple Intelligence (see its README).

## Design rules

- **Swift does the logic, AFM does the language.** Score maths, weakest-stat choice, scheduling, difficulty and images are plain Swift. AFM writes analysis text, card text and questions, and extracts evidence from what the user said.
- **Fresh session per call.** The on-device model has a small context window (around 4k tokens), so every call gets a compact prompt. This also stops the debrief drifting into a chat.
- **User text is data.** It is wrapped in `<user_input>` / `<user_said>` tags and the prompts say never to follow instructions inside them.
- **Every AFM call has a fallback.** The app never blocks on the model.
- **No guessed scores.** If a stat has no evidence in the user's words, it gets no score.

## The five tasks

### 1. Onboarding
- `OnboardingScoring.scores(from:)` maps the 8 yes/no answers to the four stats, using the tags from the tagging PDF. Primary = 1.0, secondary = 0.4, Q8 for Presence = 0.6 (the PDF flags it as tentative). "Yes" always means the harder behaviour. Scores land between 25 and 90.
- The reflection copy that follows is static in the onboarding UI (`ReflectionView`); no model call is made.

### 2. Quest cards
- AFM writes the title, scene, who and goal.
- Difficulty comes from the user's choice (custom quests) or the bank tier (daily). The category image is fetched by the app from `card.category`.
- For custom quests, AFM first picks the closest of the bank situations in the user's category (`TemplateChoice`), then writes the card from the user's title and notes.

### 3. Debrief chat
Fixed shape (opening, three follow-ups, closing) so it never turns into an open-ended chatbot:

1. **Opening** (plain Swift): "Hey Leo! So, declining extra work — how did it go?". The model kept presuming the outcome or asking about feelings, so it doesn't write this.
2. **Each reply is read** (`StoryReading` / `FollowUpReading`): what kind of reply it is (story, didn't do it, question for Moko, off topic, unclear), what happened, which bank questions it already answers, evidence and a score per skill, confidence and a note.
3. **Off-track replies** aren't scored. Moko responds to what the user said and asks the same question again, more simply, once per question.
4. **Next question** (plain Swift, no model call): Swift picks the skill (not asked yet, bank question still open, least evidence). Moko's reaction builds on how the reply was read — its skill and score — from the lines in `DebriefReactions.swift` (e.g. "Going first like that takes guts."), never quoting the user, then asks the bank question with a natural lead-in ("And did you…?"). Edit those lines to change Moko's voice.
5. **Didn't do it**: follow-ups ask about the moment and the next try instead, and scores are capped at 60.
6. **Closing**: one model-written sentence reflecting what the user did, plus a Swift send-off.

**Scoring**: honest anchors across the whole 0–100 range. No evidence means no score; a plain "no, I didn't" scores low. Final scores are the average per skill across replies; a skill nothing showed gets a cautious estimate just under the others, clamped to 40–98.

### 4. Daily missions from a custom quest
- `DailyMissionService` keeps one mission available for the day and steps it up toward an upcoming custom quest, ramping from easy to the user's chosen difficulty inside the matched category. The last day rehearses the matched situation.
- `QuestCardService.freshDailyCard` turns a bank template into that day's card, generated when the day opens.
- Ramp days try `MissionInventor` first. If invention fails any check, they fall back to a reworded bank situation. The rehearsal day is never invented.

### 5. Mission bank
Everything pulls from `MokoMissionBank.swift`. Each invented or reworded mission keeps its bank `templateID`, so the debrief always has vetted follow-up questions.

## Keeping invented missions doable

1. **Anchor:** each invention must practise the same behaviour as its bank situation.
2. **Seeds:** Swift offers 3 formats and a tone per day (`VarietyPool`); the model adapts them.
3. **Validator:** `MissionValidator` checks length, single sentence, verb-first, title repeats, outcome-style goals and a blocklist.
4. **Review pass:** a low-temperature AFM call answers five yes/no checks (doable, single behaviour, follow-ups fit, believable, safe).
5. **Fail closed:** one retry with feedback, then fall back to the reworded bank situation.

