//
//  SimulationSceneView.swift
//  Moko
//
//  Full-screen illustrated practice scene matching the reference cards:
//  top floating bar, illustrated capybara backdrop, white dialogue card,
//  warm yellow suggestion box, and bottom Type / Speak / Next dock.
//

import SwiftData
import SwiftUI

/// Full-screen rehearsal view for any situation in the Simulate tab.
struct SimulationSceneView: View {
    let situation: SimulationSituation

    // SwiftUI dismisses this pushed view back to the Scenes picker.
    @Environment(\.dismiss) private var dismiss
    // Opens iOS Settings if the user denied mic or speech access.
    @Environment(\.openURL) private var openURL
    // Saves the finished practice to the streak history.
    @Environment(\.modelContext) private var modelContext

    // @State keeps the live voice/text practice session alive across redraws.
    @State private var session: PracticeCallSession
    @State private var nervesBefore = 3
    @State private var nervesAfter = 2
    @State private var showBriefing = false
    @State private var showTypeField = false
    @State private var typed = ""
    @State private var showSettingsAlert = false
    @State private var harderSituation: SimulationSituation?
    // Stops one practice from counting twice.
    @State private var didRecordPractice = false
    // True once the scene has finished, to show the celebration Lottie.
    @State private var showCompletion = false
    // True once the scene has opened, so the art and close-up fade in.
    @State private var sceneOpen = false
    @FocusState private var isTypingFocused: Bool

    init(situation: SimulationSituation) {
        self.situation = situation
        _session = State(initialValue: PracticeCallSession(situation: situation))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            sceneBackground

            VStack(spacing: 10) {
                topFloatingBar
                // Small goal window stays on screen while the user practises.
                if session.phase != .finished {
                    goalWindow
                }
                Spacer(minLength: 16)

                if session.phase == .finished || session.isScoring {
                    SimulationDebriefCard(
                        situation: situation,
                        timeline: session.timeline,
                        report: session.report,
                        isScoring: session.isScoring,
                        nervesBefore: $nervesBefore,
                        nervesAfter: $nervesAfter,
                        onRetry: restart,
                        onTryHarder: situation.harderSibling.map { harder in
                            { harderSituation = harder }
                        },
                        onDone: { dismiss() }
                    )
                } else {
                    dialogueCard
                    if showTypeField {
                        typedReplyBar
                    }
                    if let hint = session.inputHint, !session.isRecording {
                        Text(hint)
                            .mokoText(MokoFont.Typeface.caption)
                            .foregroundStyle(DebriefStyle.danger)
                            .multilineTextAlignment(.center)
                    }
                    bottomDock
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .overlay {
            if showCompletion {
                VStack(spacing: 12) {
                    MokoLottieView(animation: .confetti2)
                        .frame(width: 240, height: 240)
                        .accessibilityHidden(true)
                    Text("Nice work!")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(MokoColor.night)
                    Text("Thanks for practising. Taking you back to Simulate.")
                        .font(.system(size: 15, weight: .medium, design: .rounded))
                        .foregroundStyle(MokoColor.nightMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(MokoColor.surface.opacity(0.6))
                .transition(.opacity)
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        // `.task` starts Moko's spoken greeting and shows the goal in the Dynamic Island.
        .task {
            session.start()
            await syncLiveActivity()
        }
        // Open the scene with a soft fade and scale when the screen appears.
        .onAppear {
            withAnimation(.easeOut(duration: 0.45)) {
                sceneOpen = true
            }
        }
        .onDisappear {
            session.stop()
            // Back to today's quest quick facts in the Dynamic Island.
            Task { await SettingsStore.shared.liveActivities.showToday() }
        }
        // Watches permission denials with the two-value onChange form.
        .onChange(of: session.permissionDenied) { _, denied in
            if denied {
                showSettingsAlert = true
                session.permissionDenied = false
            }
        }
        .onChange(of: session.phase) { _, phase in
            if phase == .finished {
                nervesAfter = max(1, nervesBefore - 1)
                recordPractice()
                showCompletion = true
                Task { await syncLiveActivity() }
                // Congratulate, then exit to the Simulate screen automatically.
                Task {
                    try? await Task.sleep(for: .seconds(2.5))
                    guard !Task.isCancelled else { return }
                    dismiss()
                }
            }
        }
        // Each new step updates the step and ring in the Dynamic Island.
        .onChange(of: session.goalStepText) { _, _ in
            Task { await syncLiveActivity() }
        }
        // "Try harder" opens a harder scene in the same setting.
        .fullScreenCover(item: $harderSituation) { harder in
            NavigationStack {
                SimulationSceneView(situation: harder)
            }
        }
        .sheet(isPresented: $showBriefing) {
            SimulationBriefingSheet(
                situation: situation,
                nervesBefore: $nervesBefore,
                isMuted: session.isVoiceMuted,
                onToggleMute: { session.toggleMute() },
                onClose: { showBriefing = false }
            )
            .presentationDetents([.medium])
        }
        .alert("Microphone & Speech Access Needed", isPresented: $showSettingsAlert) {
            Button("Open Settings") {
                if let url = URL(string: "app-settings:") {
                    openURL(url)
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow Microphone and Speech Recognition in Settings to speak out loud, or tap a hint or Type below.")
        }
        // `.sensoryFeedback` gives gentle tactile taps when a reply lands or practice wraps up.
        .sensoryFeedback(.impact(weight: .light), trigger: session.lastUserLine)
        .sensoryFeedback(.success, trigger: session.phase == .finished)
    }

    // MARK: - Backdrop

    private var sceneBackground: some View {
        ZStack(alignment: .bottom) {
            MokoColor.skyTint
                .ignoresSafeArea()

            VStack(spacing: 0) {
                SimulationSceneArt(
                    kind: situation.kind,
                    mood: activeMood,
                    isAnimated: true
                )
                .frame(maxWidth: .infinity)
                .frame(height: 520)
                // Fade the art in so the scene feels like it opens.
                .opacity(sceneOpen ? 1 : 0)
                Spacer(minLength: 0)
            }
            .ignoresSafeArea(edges: .top)

            // Close-up of the speaker: blinks and talks with the voice.
            // Positioned below the two-row header and goal card so buttons never overlap it.
            if sceneOpen && session.phase != .finished {
                SimCapyCloseUp(
                    mood: activeMood,
                    isTalking: session.isTalking,
                    size: 112
                )
                .scaleEffect(session.isTalking ? 1.06 : 1)
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: session.isTalking)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 18)
                .padding(.top, 168)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
            }

            // Soft gradient blends the illustrated lower edge into the clean UI dock.
            LinearGradient(
                colors: [
                    MokoColor.skyTint.opacity(0),
                    MokoColor.skyTint.opacity(0.92),
                    MokoColor.skyTint
                ],
                startPoint: UnitPoint(x: 0.5, y: 0.42),
                endPoint: UnitPoint(x: 0.5, y: 0.72)
            )
            .ignoresSafeArea()
        }
    }

    private var activeMood: MokoMood {
        switch session.phase {
        case .speaking: return situation.mood
        case .listening: return .listening
        case .thinking: return .curious
        case .wrapUp, .finished: return .cheer
        case .ready: return situation.mood
        }
    }

    // MARK: - Top Bar

    /// Two clean rows keep every control roomy, single-line and easy to tap on all iPhone widths.
    private var topFloatingBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Spacer(minLength: 4)

                HStack(spacing: 6) {
                    Circle()
                        .fill(SimArtPalette.sageMid)
                        .frame(width: 7, height: 7)
                    Text(situation.locationTitle)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MokoColor.night)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 13)
                .frame(height: 40)
                .background(MokoColor.surface.opacity(0.95), in: Capsule())
                .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)

                Spacer(minLength: 4)

                Button {
                    showBriefing = true
                } label: {
                    Image(systemName: "questionmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(MokoColor.night)
                        .frame(width: 40, height: 40)
                        .background(MokoColor.surface.opacity(0.95), in: Circle())
                        .contentShape(Circle())
                        .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)
                }
                .fixedSize()
                .buttonStyle(MokoPressStyle())
                .accessibilityLabel("Scene info and sound settings")
            }

            if session.phase != .finished {
                HStack(spacing: 10) {
                    // Ends the whole practice session without scoring and returns to scenes.
                    Button {
                        session.stop()
                        dismiss()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "xmark")
                                .font(.system(size: 12, weight: .bold))
                            Text("End session")
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(MokoColor.nightMuted)
                        .padding(.horizontal, 14)
                        .frame(height: 38)
                        .background(MokoColor.surface.opacity(0.95), in: Capsule())
                        .overlay(Capsule().stroke(MokoColor.night.opacity(0.08), lineWidth: 1))
                        .contentShape(Capsule())
                        .shadow(color: MokoColor.night.opacity(0.06), radius: 4, y: 2)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .buttonStyle(MokoPressStyle())
                    .accessibilityLabel("End session")

                    Spacer(minLength: 8)

                    // Finishes the scene early and scores the user's practice.
                    Button {
                        session.skipToWrapUp()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark")
                                .font(.system(size: 12, weight: .bold))
                            Text("Finish")
                                .font(.system(size: 13, weight: .bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(SimArtPalette.sageDark, in: Capsule())
                        .contentShape(Capsule())
                        .shadow(color: MokoColor.night.opacity(0.1), radius: 5, y: 2)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .buttonStyle(MokoPressStyle())
                    .accessibilityLabel("Finish practice")
                }
            }
        }
        .padding(.top, 8)
    }

    // MARK: - Dialogue Card

    private var dialogueCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("\(situation.speakerRole) · \(session.progressText)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SimArtPalette.sageMid)

                Spacer()

                Text(statusBadgeText)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(situation.badgeInk)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(situation.badgeFill, in: Capsule())
            }

            Text(session.currentLine)
                .mokoText(MokoFont.Typeface.body)
                .foregroundStyle(MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)

            if !session.lastUserLine.isEmpty {
                HStack {
                    Spacer(minLength: 20)
                    Text("“\(session.lastUserLine)”")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(SimArtPalette.sageDark)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(SimArtPalette.wallSage.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: MokoColor.night.opacity(0.08), radius: 12, y: 4)
    }

    private var statusBadgeText: String {
        switch session.phase {
        case .speaking: return "Speaking"
        case .thinking: return "Thinking"
        case .listening: return "Listening"
        case .wrapUp: return "Wrapping up"
        case .ready, .finished: return situation.difficultyLabel
        }
    }

    // MARK: - Goal Window

    /// Small floating window with the scene goal and the step count.
    private var goalWindow: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "target")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MokoColor.night)
                .frame(width: 28, height: 28)
                .background(Circle().fill(MokoColor.sunshine))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("Goal · \(session.goalStepText)")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(SimArtPalette.sageMid)
                Text(situation.goal)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(MokoColor.night)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(MokoColor.surface.opacity(0.95), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Goal: \(situation.goal). \(session.goalStepText).")
    }

    // MARK: - Bottom Dock

    private var typedReplyBar: some View {
        HStack(spacing: 8) {
            TextField("Type what you'd say…", text: $typed)
                .font(.system(size: 14))
                .foregroundStyle(MokoColor.night)
                .focused($isTypingFocused)
                .submitLabel(.send)
                .onSubmit(sendTyped)

            Button(action: sendTyped) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(SimArtPalette.sageDark, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(MokoPressStyle())
            .accessibilityLabel("Send typed reply")
        }
        .padding(.leading, 16)
        .padding(.trailing, 7)
        .frame(height: 50)
        .background(MokoColor.surface, in: Capsule())
        .overlay(Capsule().stroke(MokoColor.night.opacity(0.08), lineWidth: 1))
    }

    private var bottomDock: some View {
        HStack(spacing: 12) {
            Button {
                showTypeField.toggle()
                isTypingFocused = showTypeField
            } label: {
                Label("Type", systemImage: "keyboard")
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(1)
                    .foregroundStyle(MokoColor.night)
                    .padding(.horizontal, 18)
                    .frame(height: 50)
                    .background(MokoColor.surface, in: Capsule())
                    .overlay(Capsule().stroke(MokoColor.night.opacity(0.08), lineWidth: 1))
                    .contentShape(Capsule())
            }
            .fixedSize(horizontal: true, vertical: false)
            .buttonStyle(MokoPressStyle())

            Button {
                Task { await session.toggleListening() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: session.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text(session.isRecording ? "Stop" : "Speak")
                        .font(.system(size: 15, weight: .bold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(session.isRecording ? MokoColor.tangerineEdge : SimArtPalette.sageDark, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(MokoPressStyle())
        }
        .padding(.top, 2)
    }

    private func sendTyped() {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        typed = ""
        showTypeField = false
        isTypingFocused = false
        session.submit(typed: clean)
    }

    /// Sends the scene goal and step to the Dynamic Island for quick access.
    private func syncLiveActivity() async {
        let state = LiveActivityController.simulateState(
            scene: situation.locationTitle,
            role: situation.speakerRole,
            goal: situation.goal,
            stepText: session.phase == .finished ? "Done" : session.goalStepText,
            progress: session.goalProgress,
            stepIndex: session.phase == .finished ? session.goalStepCount : session.goalStepIndex,
            stepCount: session.goalStepCount,
            durationMinutes: session.goalDurationMinutes,
            startedAt: session.startedAt
        )
        await SettingsStore.shared.liveActivities.show(state, title: "Moko practice")
    }

    private func restart() {
        session.stop()
        session = PracticeCallSession(situation: situation)
        showTypeField = false
        typed = ""
        didRecordPractice = false
        session.start()
    }

    /// Saves today's practice to the streak and refreshes the Home Screen widgets.
    private func recordPractice() {
        guard !didRecordPractice else { return }
        didRecordPractice = true
        _ = StreakService.shared.recordActivity(
            type: .practice,
            referenceID: nil,
            in: modelContext
        )
        let records = (try? modelContext.fetch(FetchDescriptor<ActivityRecord>())) ?? []
        MokoStreakWidgetSnapshot.update(from: records)
    }
}

/// Compatibility wrapper so QuestLibraryView can open any quest in the new illustrated scene UI.
struct SimulationScreen: View {
    let questTitle: String

    var body: some View {
        SimulationSceneView(situation: SimulationSituation.matching(questTitle: questTitle))
    }
}

#Preview {
    NavigationStack {
        SimulationSceneView(situation: SimulationSituation.all[0])
    }
}
