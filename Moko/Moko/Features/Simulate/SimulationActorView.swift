//
//  SimulationActorView.swift
//  Moko
//
//  A small animated capybara close-up for the Simulate scene. The eyes blink
//  now and then, and the mouth opens and closes while the actor line is spoken.
//  Reduce Motion keeps the mouth still and stops the blinking.
//

import SwiftUI

/// Close-up capybara head with blinking eyes and a talking mouth.
struct SimCapyCloseUp: View {
    // Mood picks the eyebrow tilt and cheek tint.
    var mood: MokoMood = .wave
    // True while the voice is playing, so the mouth moves.
    var isTalking: Bool = false
    var size: CGFloat = 116

    // The phone setting "Reduce Motion". If it is on, the face stays still.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // True for a short moment during one blink.
    @State private var isBlinking = false
    // True while the mouth is open in the talking loop.
    @State private var mouthOpen = false

    var body: some View {
        ZStack {
            // Soft round backdrop behind the head.
            Circle()
                .fill(Color.white)
                .overlay(Circle().stroke(SimArtPalette.sageSoft, lineWidth: 3))
                .shadow(color: MokoColor.night.opacity(0.12), radius: 10, y: 4)

            // Ears behind the head.
            HStack(spacing: size * 0.42) {
                ear
                ear
            }
            .offset(y: -size * 0.26)

            // Head: a warm tan oval.
            Ellipse()
                .fill(Color(red: 0.74, green: 0.56, blue: 0.38))
                .frame(width: size * 0.72, height: size * 0.64)
                .offset(y: size * 0.04)

            // Lighter muzzle.
            Ellipse()
                .fill(Color(red: 0.86, green: 0.72, blue: 0.54))
                .frame(width: size * 0.42, height: size * 0.32)
                .offset(y: size * 0.17)

            // Eyes: round dots that become thin lines while blinking.
            HStack(spacing: size * 0.26) {
                eye
                eye
            }
            .offset(y: -size * 0.04)

            // Nose and mouth on the muzzle.
            VStack(spacing: size * 0.015) {
                Ellipse()
                    .fill(Color(red: 0.28, green: 0.20, blue: 0.14))
                    .frame(width: size * 0.11, height: size * 0.075)
                mouth
            }
            .offset(y: size * 0.14)
        }
        .frame(width: size, height: size)
        // Small sound icon when the actor speaks, so the talking state is clear.
        .overlay(alignment: .bottomTrailing) {
            if isTalking {
                Image(systemName: "waveform")
                    .font(.system(size: size * 0.13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: size * 0.30, height: size * 0.30)
                    .background(Circle().fill(SimArtPalette.sageDark))
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .symbolEffect(.variableColor.iterative, isActive: isTalking)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityHidden(true)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isTalking)
        // Gentle bob while talking (skipped with Reduce Motion).
        .offset(y: isTalking && !reduceMotion ? -1.5 : 0)
        .animation(.easeInOut(duration: 0.4), value: isTalking)
        // Blink loop: wait a few seconds, blink once, repeat.
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Double.random(in: 2.4...4.8)))
                guard !Task.isCancelled else { break }
                isBlinking = true
                try? await Task.sleep(for: .milliseconds(130))
                isBlinking = false
            }
        }
        // Mouth loop: flips open and closed while a line is spoken.
        .task(id: isTalking) {
            guard isTalking else {
                mouthOpen = false
                return
            }
            guard !reduceMotion else {
                // Reduce Motion: show a small open mouth, no flapping.
                mouthOpen = true
                return
            }
            // Open and close the mouth with a soft fade while the voice plays.
            while !Task.isCancelled {
                withAnimation(.easeInOut(duration: 0.12)) { mouthOpen = true }
                try? await Task.sleep(for: .milliseconds(160))
                withAnimation(.easeInOut(duration: 0.12)) { mouthOpen = false }
                try? await Task.sleep(for: .milliseconds(130))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isTalking ? "Speaker talking" : "Speaker listening")
    }

    private var ear: some View {
        Ellipse()
            .fill(Color(red: 0.62, green: 0.45, blue: 0.30))
            .frame(width: size * 0.16, height: size * 0.14)
    }

    @ViewBuilder
    private var eye: some View {
        if isBlinking {
            // Closed eye: a thin dark line.
            Capsule()
                .fill(Color(red: 0.20, green: 0.14, blue: 0.10))
                .frame(width: size * 0.10, height: size * 0.022)
        } else {
            // Open eye: a dark round dot.
            Circle()
                .fill(Color(red: 0.20, green: 0.14, blue: 0.10))
                .frame(width: size * 0.085, height: size * 0.085)
        }
    }

    @ViewBuilder
    private var mouth: some View {
        if mouthOpen {
            // Open mouth while speaking.
            Ellipse()
                .fill(Color(red: 0.32, green: 0.16, blue: 0.14))
                .frame(width: size * 0.13, height: size * 0.11)
        } else {
            // Closed mouth: a small dark line.
            Capsule()
                .fill(Color(red: 0.32, green: 0.16, blue: 0.14))
                .frame(width: size * 0.13, height: size * 0.03)
        }
    }
}

#Preview("Close-up") {
    HStack(spacing: 16) {
        SimCapyCloseUp(mood: .wave, isTalking: false)
        SimCapyCloseUp(mood: .curious, isTalking: true)
    }
    .padding()
}
