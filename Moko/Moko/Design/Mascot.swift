//
//  Mascot.swift
//  Moko
//
//  The shared, still Moko picture used across the app.
//

import SwiftUI

// MARK: - Mood

/// How a screen describes Moko.
enum MokoMood: String, CaseIterable {
    case idle
    case wave
    case cheer
    case listening
    case sleepy
    case oops
    case curious
    case nervous

    var assetName: String {
        switch self {
        case .idle: "MokoPoseResting"
        case .wave: "MokoPoseWave"
        case .cheer: "MokoPoseCheer"
        case .listening: "MokoPoseThinking"
        case .sleepy: "MokoPoseSleepy"
        case .oops: "MokoPoseConcerned"
        case .curious: "MokoPoseCurious"
        case .nervous: "MokoPoseNervous"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .idle: "Moko sitting quietly"
        case .wave: "Moko waving"
        case .cheer: "Moko celebrating"
        case .listening: "Moko thinking"
        case .sleepy: "Moko sleeping"
        case .oops: "Moko looking concerned"
        case .curious: "Moko looking curious"
        case .nervous: "Moko feeling nervous"
        }
    }
}

// MARK: - Body mascot

/// A shared still illustration keeps Moko consistent across the app.
struct MokoMascot: View {
    var mood: MokoMood = .idle
    var size: CGFloat = 200

    var body: some View {
        Image(mood.assetName)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityLabel(mood.accessibilityLabel)
    }
}

#Preview("Moods") {
    HStack(spacing: 16) {
        MokoMascot(mood: .idle, size: 100)
        MokoMascot(mood: .wave, size: 100)
        MokoMascot(mood: .cheer, size: 100)
        MokoMascot(mood: .listening, size: 100)
        MokoMascot(mood: .sleepy, size: 100)
        MokoMascot(mood: .oops, size: 100)
        MokoMascot(mood: .curious, size: 100)
        MokoMascot(mood: .nervous, size: 100)
    }
    .padding()
}
