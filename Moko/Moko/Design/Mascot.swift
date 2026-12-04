//
//  Mascot.swift
//  Moko
//
//  Everything that draws Moko. The body mascot is one view driven by
//  `MokoMood`; the auth screens use a small drawn head that blinks.
//

import SwiftUI

// MARK: - Mood

/// How Moko feels. One enum drives every body pose.
enum MokoMood: String, CaseIterable {
    case idle       // Neutral, breathing gently.
    case waving     // Happy arm wave.
    case celebrate  // Bigger, lively wave for completions.
    case sleeping   // Faded and still.
}

// MARK: - Body mascot

/// The Moko capybara. Drawn from two layers: the body and the arm, so the paw
/// can wave around the shoulder joint while the body stays still.
struct MokoMascot: View {
    var mood: MokoMood = .idle
    var size: CGFloat = 200

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    // Where the arm joins the body, as a fraction of the image.
    private let shoulder = UnitPoint(x: 0.347, y: 0.518)

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            // A slow breath makes even the still pose feel alive.
            let breathing = reduceMotion ? 1 : 1 + sin(t * 2) * 0.02

            ZStack {
                Image("MokoBody")
                    .resizable()
                    .scaledToFit()
                Image("moko_arm")
                    .resizable()
                    .scaledToFit()
                    .rotationEffect(.degrees(armAngle(at: t)), anchor: shoulder)
            }
            .scaleEffect(breathing)
        }
        .frame(width: size, height: size)
        // Entrance: grow into place from a little small and low.
        .scaleEffect(appeared ? 1 : 0.85)
        .opacity(moodOpacity * (appeared ? 1 : 0))
        .offset(y: appeared || reduceMotion ? 0 : size * 0.12)
        .accessibilityLabel(accessibilityText)
        .task {
            withAnimation(reduceMotion ? MokoScreenTheme.Motion.crossfade : MokoScreenTheme.Motion.mascotEntrance) {
                appeared = true
            }
        }
    }

    // The paw angle for the current moment.
    private func armAngle(at t: Double) -> Double {
        guard !reduceMotion else { return 0 }

        switch mood {
        case .waving, .celebrate:
            // Wave for 3.2 s, rest 1.6 s. The envelope softens the start and end.
            let cycle = t.truncatingRemainder(dividingBy: 4.8)
            let waving = cycle < 3.2
            let envelope = waving ? min(1, min(cycle / 0.25, (3.2 - cycle) / 0.25)) : 0
            return waving ? sin(cycle * .pi * (3.0 / 3.2)) * 18 * envelope : 0
        case .idle:
            // A quiet sway every five seconds.
            let cycle = t.truncatingRemainder(dividingBy: 5)
            return sin(cycle * .pi * 2 / 5) * 4
        case .sleeping:
            return 0
        }
    }

    private var moodOpacity: Double {
        mood == .sleeping ? 0.7 : 1
    }

    private var accessibilityText: String {
        switch mood {
        case .idle: "Moko"
        case .waving, .celebrate: "Moko waves hello"
        case .sleeping: "Moko is resting"
        }
    }
}

// MARK: - Auth head

/// A close-up of Moko's head for the auth screens. Every few seconds the eyes
/// close for a moment, then open again. Drawn with shapes, so it needs no image.
struct MokoBlinkingHead: View {
    /// How wide the head is, in points. Everything else grows from this.
    var size: CGFloat = 320

    @State private var isBlinking = false

    // The face is a touch shorter than it is wide.
    private var height: CGFloat { size * 0.94 }

    // Fur colours, taken from the Moko mascot artwork.
    private let fur = Color(hex: 0xEA9D4F)
    private let furShade = Color(hex: 0xCE8340)
    private let innerEar = Color(hex: 0x8C4F2E)
    private let muzzle = Color(hex: 0xB5794C)
    private let outline = Color(hex: 0x3A1F16)
    private let blush = Color(hex: 0xF19A93)

    var body: some View {
        ZStack {
            // Ears sit behind the face and twitch a little when Moko blinks.
            ear(at: CGPoint(x: size * 0.21, y: height * 0.24))
                .rotationEffect(.degrees(isBlinking ? -5 : 0), anchor: .bottom)
            ear(at: CGPoint(x: size * 0.79, y: height * 0.24))
                .rotationEffect(.degrees(isBlinking ? 5 : 0), anchor: .bottom)

            // The big round face reads as a soft capybara head.
            Circle()
                .fill(fur)
                .frame(width: size * 0.94, height: size * 0.94)
                .overlay { Circle().strokeBorder(outline, lineWidth: size * 0.013) }
                .position(x: size * 0.5, y: height * 0.56)

            // Soft pink cheeks.
            Ellipse()
                .fill(blush.opacity(0.85))
                .frame(width: size * 0.13, height: size * 0.065)
                .position(x: size * 0.22, y: height * 0.64)
            Ellipse()
                .fill(blush.opacity(0.85))
                .frame(width: size * 0.13, height: size * 0.065)
                .position(x: size * 0.78, y: height * 0.64)

            // The muzzle, with nostrils and a small smile.
            Ellipse()
                .fill(muzzle)
                .frame(width: size * 0.40, height: size * 0.26)
                .position(x: size * 0.5, y: height * 0.68)
            nostril.position(x: size * 0.455, y: height * 0.645)
            nostril.position(x: size * 0.545, y: height * 0.645)
            smile.position(x: size * 0.5, y: height * 0.725)

            // Both eyes blink together.
            eye.position(x: size * 0.355, y: height * 0.50)
            eye.position(x: size * 0.645, y: height * 0.50)
        }
        .frame(width: size, height: height)
        // Blink loop: wait, close, open, repeat while on screen.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                withAnimation(.easeInOut(duration: 0.09)) { isBlinking = true }
                try? await Task.sleep(for: .milliseconds(130))
                withAnimation(.easeInOut(duration: 0.12)) { isBlinking = false }
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Pieces

    /// One ear: a fur circle with a darker circle inside.
    private func ear(at point: CGPoint) -> some View {
        ZStack {
            Circle()
                .fill(furShade)
                .frame(width: size * 0.27, height: size * 0.27)
                .overlay { Circle().strokeBorder(outline, lineWidth: size * 0.012) }
            Circle()
                .fill(innerEar.opacity(0.55))
                .frame(width: size * 0.13, height: size * 0.13)
        }
        .position(point)
    }

    /// An open eye with two shine dots, or a closed line while blinking.
    private var eye: some View {
        ZStack {
            ZStack {
                Ellipse()
                    .fill(outline)
                    .frame(width: size * 0.115, height: size * 0.135)
                Circle()
                    .fill(.white)
                    .frame(width: size * 0.036, height: size * 0.036)
                    .offset(x: -size * 0.026, y: -size * 0.030)
                Circle()
                    .fill(.white.opacity(0.8))
                    .frame(width: size * 0.016, height: size * 0.016)
                    .offset(x: size * 0.028, y: size * 0.022)
            }
            .opacity(isBlinking ? 0 : 1)

            Capsule()
                .fill(outline)
                .frame(width: size * 0.13, height: size * 0.024)
                .opacity(isBlinking ? 1 : 0)
        }
    }

    private var nostril: some View {
        Ellipse()
            .fill(outline.opacity(0.85))
            .frame(width: size * 0.030, height: size * 0.024)
    }

    private var smile: some View {
        Path { path in
            path.move(to: CGPoint(x: 0, y: 0))
            path.addQuadCurve(
                to: CGPoint(x: size * 0.075, y: 0),
                control: CGPoint(x: size * 0.0375, y: size * 0.038)
            )
        }
        .stroke(outline, style: StrokeStyle(lineWidth: size * 0.014, lineCap: .round))
        .frame(width: size * 0.075, height: size * 0.04)
    }
}

#Preview("Moods") {
    HStack(spacing: 16) {
        MokoMascot(mood: .idle, size: 100)
        MokoMascot(mood: .waving, size: 100)
        MokoMascot(mood: .celebrate, size: 100)
        MokoMascot(mood: .sleeping, size: 100)
    }
    .padding()
}
