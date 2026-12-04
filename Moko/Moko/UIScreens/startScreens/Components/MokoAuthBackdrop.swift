//
//  MokoAuthBackdrop.swift
//  Moko
//
//  The soft mint page behind the auth screens, with a few friendly shapes
//  in the corners. Same colours as the onboarding cards so the two flows
//  feel like one app.
//

import SwiftUI

// MokoAuthPalette now lives in Design/Theme.swift.

struct MokoAuthBackdrop: View {
    var body: some View {
        ZStack {
            // A calm mint-to-white wash, like the top of the onboarding flow.
            LinearGradient(
                colors: [MokoAuthPalette.mintLight, .white],
                startPoint: .top,
                endPoint: .bottom
            )

            // Big lime blob, half off the top-left corner.
            Circle()
                .fill(MokoAuthPalette.lime)
                .frame(width: 250, height: 250)
                .offset(x: -175, y: -330)

            // Lavender circle on the top-right, peeking in from the edge.
            Circle()
                .fill(MokoAuthPalette.lavender)
                .frame(width: 170, height: 170)
                .offset(x: 172, y: -292)

            // One small ink dot, like a full stop in the sky.
            Circle()
                .fill(MokoAuthPalette.ink)
                .frame(width: 62, height: 62)
                .offset(x: 56, y: -344)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

#Preview {
    MokoAuthBackdrop()
}
