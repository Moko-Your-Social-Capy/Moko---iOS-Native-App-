import SwiftUI

/// Adds a gentle, reduced-motion-aware idle bob to Moko's transparent artwork.
struct MokoAnimatedMascotView: View {
    let mood: MokoMood
    let size: CGFloat

    // This setting keeps Moko still for people who reduce motion.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion {
            MokoMascot(mood: mood, size: size)
        } else {
            MokoMascot(mood: mood, size: size)
                // PhaseAnimator gives the transparent artwork a gentle idle bob.
                .phaseAnimator([false, true]) { content, isRaised in
                    content
                        .offset(y: isRaised ? -5 : 5)
                        .rotationEffect(.degrees(isRaised ? 1 : -1))
                } animation: { _ in
                    .easeInOut(duration: 1.35)
                }
        }
    }
}
