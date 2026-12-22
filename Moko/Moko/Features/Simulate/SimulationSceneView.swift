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
                Spacer(minLength: 16)

                if session.phase == .finished {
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
                    if !session.isRecording && !showTypeField {
                        suggestionBox
                    }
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
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        // `.task` starts Moko's spoken greeting as soon as the scene opens.
        .task {
            session.start()
        }
        // Open the scene with a soft fade and scale when the screen appears.
        .onAppear {
            withAnimation(.easeOut(duration: 0.45)) {
                sceneOpen = true
            }
        }
        .onDisappear {
            session.stop()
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
            }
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
            Color(red: 0.98, green: 0.97, blue: 0.94)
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
            // It opens with the scene and closes when the practice ends.
            if sceneOpen && session.phase != .wrapUp && session.phase != .finished {
                SimCapyCloseUp(
                    mood: activeMood,
                    isTalking: session.isTalking,
                    size: 112
                )
                .scaleEffect(session.isTalking ? 1.06 : 1)
                .animation(.spring(response: 0.4, dampingFraction: 0.8), value: session.isTalking)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(.trailing, 18)
                .padding(.top, 64)
                .transition(.scale(scale: 0.5).combined(with: .opacity))
            }

            // Soft gradient blends the illustrated lower edge into the clean UI dock.
            LinearGradient(
                colors: [
                    Color(red: 0.98, green: 0.97, blue: 0.94).opacity(0),
                    Color(red: 0.98, green: 0.97, blue: 0.94).opacity(0.92),
                    Color(red: 0.98, green: 0.97, blue: 0.94)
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

    private var topFloatingBar: some View {
        HStack(spacing: 8) {
            Button {
                session.stop()
                dismiss()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 12, weight: .bold))
                    Text("Scenes")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(MokoColor.night)
                .padding(.horizontal, 12)
                .frame(height: 36)
                .background(MokoColor.surface.opacity(0.94), in: Capsule())
                .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)
            }
            .buttonStyle(MokoPressStyle())
            .accessibilityLabel("Back to scenes")

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Circle()
                    .fill(SimArtPalette.sageMid)
                    .frame(width: 7, height: 7)
                Text(situation.locationTitle)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(MokoColor.surface.opacity(0.94), in: Capsule())
            .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)

            Spacer(minLength: 4)

            Button {
                showBriefing = true
            } label: {
                Image(systemName: "questionmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 36, height: 36)
                    .background(MokoColor.surface.opacity(0.94), in: Circle())
                    .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)
            }
            .buttonStyle(MokoPressStyle())
            .accessibilityLabel("Scene info and sound settings")

            // The user decides when the scene ends; nothing ends automatically.
            Button {
                session.skipToWrapUp()
            } label: {
                Image(systemName: "checkmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 36, height: 36)
                    .background(MokoColor.surface.opacity(0.94), in: Circle())
                    .shadow(color: MokoColor.night.opacity(0.08), radius: 6, y: 2)
            }
            .buttonStyle(MokoPressStyle())
            .accessibilityLabel("Finish practice")
        }
        .padding(.top, 6)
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

    // MARK: - Yellow Suggestion Box

    private var suggestionBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Need a hint? Try saying something like:")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(red: 0.45, green: 0.34, blue: 0.12))

            ForEach(Array(session.currentBeat.suggestions.prefix(2)), id: \.self) { suggestion in
                Button {
                    session.useSuggestion(suggestion)
                } label: {
                    Text("“\(suggestion)”")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(MokoColor.night)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(MokoPressStyle())
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MokoColor.sunshineTint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                    .frame(width: 34, height: 34)
                    .background(SimArtPalette.sageDark, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(MokoColor.surface, in: Capsule())
        .overlay(Capsule().stroke(MokoColor.night.opacity(0.08), lineWidth: 1))
    }

    private var bottomDock: some View {
        HStack(spacing: 10) {
            Button {
                showTypeField.toggle()
                isTypingFocused = showTypeField
            } label: {
                Label("Type", systemImage: "keyboard")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(MokoColor.surface, in: Capsule())
                    .overlay(Capsule().stroke(MokoColor.night.opacity(0.08), lineWidth: 1))
            }
            .buttonStyle(MokoPressStyle())

            Button {
                Task { await session.toggleListening() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: session.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 15, weight: .semibold))
                    Text(session.isRecording ? "Stop" : "Speak")
                        .font(.system(size: 15, weight: .bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(session.isRecording ? MokoColor.tangerineEdge : SimArtPalette.sageDark, in: Capsule())
            }
            .buttonStyle(MokoPressStyle())

            Button {
                session.advanceWithoutReply()
            } label: {
                Label("Next", systemImage: "arrow.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(SimArtPalette.sageDark)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(SimArtPalette.wallSage, in: Capsule())
            }
            .buttonStyle(MokoPressStyle())
        }
    }

    private func sendTyped() {
        let clean = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        typed = ""
        showTypeField = false
        isTypingFocused = false
        session.submit(typed: clean)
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
