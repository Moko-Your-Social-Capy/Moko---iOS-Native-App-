//
//  CapyKit.swift
//  Moko
//
//  Purpose: The small capybara animation kit: Lottie character, launch fade,
//  squishy buttons, shiver on mistakes, progress/streak header and achievement card.
//  The JSON files sit beside this file in Features/Animations.
//

import SwiftUI
import Lottie

// Play one capybara Lottie file. If the file is missing, show a plain placeholder.
struct Capy: View {
    let name: String
    var loops = true
    // This setting keeps the character still for people who reduce motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let animation = LottieAnimation.named(name) {
                LottieView(animation: animation)
                    // Pause on a middle frame when Reduce Motion is on; otherwise play.
                    .playbackMode(reduceMotion
                        ? .paused(at: .progress(0.5))
                        : .playing(.fromProgress(0, toProgress: 1,
                                                 loopMode: loops ? .loop : .playOnce)))
                    .resizable()
                    .scaledToFit()
            } else {
                // Same-size plain placeholder so a missing file never crashes.
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.quaternary)
                    .overlay {
                        Image(systemName: "pawprint.fill")
                            .font(.title)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityHidden(true)
            }
        }
    }
}

// Covers the first screen with the launch color, then fades it away.
struct LaunchGate<Content: View>: View {
    @ViewBuilder var content: Content
    // False after the launch color has faded out.
    @State private var done = false

    var body: some View {
        ZStack {
            content
            if !done {
                Color("LaunchBackground")
                    .ignoresSafeArea()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        // Wait a moment, then fade away to show the first screen.
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.easeOut(duration: 0.35)) { done = true }
        }
    }
}

// Makes a button shrink a little while pressed.
struct SquishButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // Shrink on press, unless Reduce Motion is on.
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

// Shakes the content sideways when `trigger` goes up. Add 1 on each mistake.
struct Shiver: ViewModifier {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, x in
                view.offset(x: reduceMotion ? 0 : x)
            } keyframes: { _ in
                LinearKeyframe(-8, duration: 0.06)
                LinearKeyframe(7, duration: 0.06)
                LinearKeyframe(-4, duration: 0.06)
                LinearKeyframe(0, duration: 0.07)
            }
            // A small error tap on the phone when the shake starts.
            .sensoryFeedback(.error, trigger: trigger)
    }
}

// Shows progress as a green bar and the streak number below it.
struct ProgressHeader: View {
    let progress: Double   // 0...1
    let streak: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            Rectangle()
                .fill(.quaternary)
                .overlay {
                    Rectangle()
                        .fill(.green)
                        // Grow the fill from the left without changing the layout width.
                        .scaleEffect(x: min(max(progress, 0), 1), anchor: .leading)
                }
                .clipShape(Capsule())
                .frame(height: 12)

            Text(streak, format: .number)
                .font(.title.bold().monospacedDigit())
                .contentTransition(.numericText(value: Double(streak)))
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: progress)
        .animation(reduceMotion ? nil : .snappy, value: streak)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Progress \(Int(progress * 100)) percent, \(streak) day streak")
    }
}

// A card with a peeking capybara and a title, shown once when an achievement unlocks.
struct AchievementCard: View {
    let title: String
    // False until the card pops in.
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            Capy(name: "capy_peek", loops: false)
                .frame(height: 160)
            Text(title).font(.title2.bold())
        }
        .padding(24)
        .background(.regularMaterial, in: .rect(cornerRadius: 24))
        .scaleEffect(shown || reduceMotion ? 1 : 0.8)
        .opacity(shown ? 1 : 0)
        .onAppear {
            withAnimation(.bouncy(duration: 0.45)) { shown = true }
        }
        .sensoryFeedback(.success, trigger: shown)
    }
}
