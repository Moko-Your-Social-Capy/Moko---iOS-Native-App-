//
//  SimulationSceneArt.swift
//  Moko
//
//  Shared pastel palette and cozy room/outdoor art router for the 11 Simulate scenes.
//

import SwiftUI

/// Cozy sage, cream, and warm wood tones matching the illustrated Simulate scenes.
enum SimArtPalette {
    static let wallCream = Color(red: 0.96, green: 0.95, blue: 0.90)
    static let wallSage = Color(red: 0.85, green: 0.91, blue: 0.83)
    static let wallMint = Color(red: 0.83, green: 0.92, blue: 0.88)
    static let wallWarm = Color(red: 0.96, green: 0.91, blue: 0.81)
    static let sageDark = Color(red: 0.17, green: 0.36, blue: 0.27)
    static let sageMid = Color(red: 0.45, green: 0.63, blue: 0.51)
    static let sageSoft = Color(red: 0.68, green: 0.79, blue: 0.68)
    static let woodLight = Color(red: 0.86, green: 0.73, blue: 0.56)
    static let woodMid = Color(red: 0.73, green: 0.56, blue: 0.40)
    static let woodDark = Color(red: 0.54, green: 0.39, blue: 0.27)
    static let pot = Color(red: 0.79, green: 0.52, blue: 0.40)
    static let ink = Color(red: 0.25, green: 0.23, blue: 0.20)
    static let sky = Color(red: 0.84, green: 0.93, blue: 0.97)
    static let butter = Color(red: 0.98, green: 0.90, blue: 0.62)
    static let espresso = Color(red: 0.76, green: 0.78, blue: 0.76)
}

/// Renders the full cozy illustrated backdrop for a given situation with Moko inside it.
struct SimulationSceneArt: View {
    let kind: SimulationSituationKind
    let mood: MokoMood
    var isAnimated: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // Gently sways Moko slightly when the scene is live.
    @State private var floatOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height

            ZStack {
                switch kind {
                case .coffeeShop:
                    CoffeeShopSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .studyDesk:
                    StudyDeskSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .officeChat:
                    OfficeChatSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .cafeTable:
                    CafeTableSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .kitchen:
                    KitchenSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .livingRoom:
                    LivingRoomSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .parkTrail:
                    ParkTrailSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .meadowPicnic:
                    MeadowPicnicSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .bookshop:
                    BookshopSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .marketCounter:
                    MarketCounterSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                case .frontDesk:
                    FrontDeskSceneLayer(w: w, h: h, mood: mood, floatOffset: floatOffset)
                }
            }
            .frame(width: w, height: h)
            .clipped()
        }
        // `.task` starts a gentle idle breath motion once the scene appears.
        .task {
            guard isAnimated && !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) {
                floatOffset = -5
            }
        }
    }
}

/// Small decorative potted plant shared across indoor scenes.
struct SimPottedPlant: View {
    let scale: CGFloat
    var potColor: Color = SimArtPalette.pot
    var leafColor: Color = SimArtPalette.sageMid

    var body: some View {
        VStack(spacing: -4 * scale) {
            ZStack {
                Capsule()
                    .fill(leafColor.opacity(0.85))
                    .frame(width: 14 * scale, height: 32 * scale)
                    .rotationEffect(.degrees(-26))
                    .offset(x: -10 * scale, y: 2 * scale)
                Capsule()
                    .fill(leafColor)
                    .frame(width: 14 * scale, height: 36 * scale)
                    .rotationEffect(.degrees(22))
                    .offset(x: 10 * scale, y: 2 * scale)
                Capsule()
                    .fill(SimArtPalette.sageDark.opacity(0.75))
                    .frame(width: 13 * scale, height: 38 * scale)
            }
            RoundedRectangle(cornerRadius: 6 * scale, style: .continuous)
                .fill(potColor)
                .frame(width: 28 * scale, height: 22 * scale)
        }
    }
}

/// Small framed botanical artwork hung on interior walls.
struct SimBotanicalFrame: View {
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.white)
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(SimArtPalette.woodMid.opacity(0.65), lineWidth: 3)
            )
            .overlay {
                VStack(spacing: 2) {
                    Capsule()
                        .fill(SimArtPalette.sageMid)
                        .frame(width: width * 0.22, height: height * 0.45)
                        .rotationEffect(.degrees(-12))
                    Capsule()
                        .fill(SimArtPalette.sageDark.opacity(0.6))
                        .frame(width: 2, height: height * 0.16)
                }
            }
            .frame(width: width, height: height)
    }
}
