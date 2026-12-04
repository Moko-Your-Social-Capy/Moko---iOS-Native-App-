//
//  OnboardingIntroView.swift
//  Moko
//
//  One calm intro screen. Moko waves from the top third, a two-line headline
//  and a short paragraph sit in the middle, and a forest-green pill closes
//  the page. His eyes blink every three seconds.
//

import SwiftUI

struct OnboardingIntroView: View {
    /// Called when the user taps "Let's Begin".
    var onLetsBegin: () -> Void = {}

    // True once the screen has faded in.
    @State private var hasAppeared = false
    // Goes up on each tap so the haptic fires.
    @State private var tapTick = 0

    // Palette from the description: pale green to white, forest text, brown body.
    private let topGreen = Color(hex: 0xCFE6C4)
    private let forest = Color(hex: 0x1B422F)
    private let brown = Color(hex: 0x5C4330)

    var body: some View {
        GeometryReader { geo in
            // Moko is about 55% of the screen width.
            let imageWidth = min(geo.size.width * 0.55, 240)
            let scale = imageWidth / 592

            VStack(spacing: 0) {
                Spacer(minLength: 24)

                // Moko stands and waves, fully visible, with a soft shadow.
                wavingMoko(width: imageWidth, scale: scale)

                // Two lines of headline, centred and roomy.
                Text("Hello,\nI'm Moko.")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .tracking(-0.5)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(forest)
                    .padding(.top, 20)

                // One short paragraph with generous line spacing.
                Text("Small daily nudges,\nan honest chat after — that's it.")
                    .font(.system(size: 16, weight: .medium, design: .rounded))
                    .foregroundStyle(brown)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .padding(.top, 14)
                    .padding(.horizontal, 24)

                Spacer(minLength: 24)

                // Full-width pill, above the safe area.
                beginButton
                    .padding(.horizontal, 24)
                    .padding(.bottom, 28)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                LinearGradient(colors: [topGreen, .white], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            )
            .opacity(hasAppeared ? 1 : 0)
            .offset(y: hasAppeared ? 0 : 10)
        }
        // Fade the whole page in once.
        .task {
            withAnimation(.easeOut(duration: 0.45)) { hasAppeared = true }
        }
    }

    // MARK: - Moko

    /// The real mascot artwork with a soft ground shadow and a blink overlay.
    private func wavingMoko(width: CGFloat, scale: CGFloat) -> some View {
        ZStack {
            // Soft shadow under his feet, so he stands on the page.
            Ellipse()
                .fill(Color.black.opacity(0.10))
                .frame(width: 110 * scale, height: 14 * scale)
                .offset(y: 362 * scale)

            // The waving mascot image.
            Image("MokoMascot")
                .resizable()
                .scaledToFit()
                .frame(width: width)

            // Blinking eyes. Fur covers the open eyes for a moment,
            // then a calm closed line draws over it.
            BlinkingEyes(scale: scale)
        }
        .frame(width: width, height: 758 * scale)
        .accessibilityHidden(true)
    }

    // MARK: - Button

    private var beginButton: some View {
        Button {
            tapTick += 1
            onLetsBegin()
        } label: {
            Text("Let's Begin")
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 56)
                .background(forest, in: Capsule())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapTick)
    }
}

/// Covers the two eyes with fur and draws closed lids, once every 3 seconds.
/// The offsets come from the eye positions in `MokoMascot.png`.
private struct BlinkingEyes: View {
    let scale: CGFloat
    @State private var isBlinking = false

    // Fur colour matches the artwork around the eyes.
    private let fur = Color(hex: 0xEA9D4F)
    private let outline = Color(hex: 0x42221A)

    var body: some View {
        ZStack {
            ForEach([-98.0, 139.0], id: \.self) { x in
                ZStack {
                    // Cover the open eye with the same fur colour.
                    Ellipse()
                        .fill(fur)
                        .frame(width: 52 * scale, height: 74 * scale)

                    // A soft closed eye line while blinking.
                    Capsule()
                        .fill(outline)
                        .frame(width: 34 * scale, height: 4 * scale)
                        .opacity(isBlinking ? 1 : 0)
                }
                .opacity(isBlinking ? 1 : 0)
                .offset(x: x * scale, y: -214 * scale)
            }
        }
        // Blink loop: wait 3s, close briefly, open again.
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                withAnimation(.easeInOut(duration: 0.08)) { isBlinking = true }
                try? await Task.sleep(for: .milliseconds(120))
                withAnimation(.easeInOut(duration: 0.10)) { isBlinking = false }
            }
        }
        .allowsHitTesting(false)
    }
}

#Preview {
    OnboardingIntroView()
}
