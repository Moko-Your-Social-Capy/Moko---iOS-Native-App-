//
//  SimulationIndoorArt.swift
//  Moko
//
//  Indoor illustrated scenes: Coffee Shop, Study Desk, Office Chat,
//  Cafe Table, Kitchen and Living Room.
//

import SwiftUI

struct CoffeeShopSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.wallSage, SimArtPalette.wallCream], startPoint: .top, endPoint: .bottom)

            // Back cafe shelves & hanging pendant lamp.
            VStack(spacing: 0) {
                Rectangle().fill(SimArtPalette.ink.opacity(0.4)).frame(width: 2, height: h * 0.11)
                Circle()
                    .trim(from: 0.5, to: 1)
                    .fill(SimArtPalette.woodMid)
                    .frame(width: w * 0.14, height: w * 0.14)
                    .offset(y: -w * 0.03)
                Spacer()
            }
            .offset(x: w * 0.24)

            // Shelf with jars & plant.
            RoundedRectangle(cornerRadius: 3)
                .fill(SimArtPalette.woodMid)
                .frame(width: w * 0.44, height: 6)
                .position(x: w * 0.30, y: h * 0.32)
            SimPottedPlant(scale: max(0.55, w / 390))
                .position(x: w * 0.20, y: h * 0.26)
            RoundedRectangle(cornerRadius: 4)
                .fill(SimArtPalette.espresso)
                .frame(width: w * 0.18, height: h * 0.16)
                .overlay(alignment: .top) {
                    RoundedRectangle(cornerRadius: 3).fill(SimArtPalette.woodDark).frame(height: 8)
                }
                .position(x: w * 0.17, y: h * 0.50)

            // Moko standing behind the counter wearing a dark green apron.
            ZStack(alignment: .bottom) {
                MokoMascot(mood: mood, size: w * 0.48)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(SimArtPalette.sageDark)
                    .frame(width: w * 0.24, height: h * 0.13)
                    .offset(y: -h * 0.02)
            }
            .offset(y: floatOffset)
            .position(x: w * 0.58, y: h * 0.49)

            // Wooden counter across the lower half.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(SimArtPalette.woodLight)
                        .frame(height: h * 0.41)
                        .overlay(alignment: .top) {
                            Rectangle().fill(SimArtPalette.woodMid).frame(height: 10)
                        }
                    // Coffee cups on the counter.
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: w * 0.07, height: w * 0.07)
                        .offset(x: w * 0.38, y: -w * 0.06)
                }
            }
        }
    }
}

struct StudyDeskSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            SimArtPalette.wallCream

            // Wide sunlit window with sage garden outside.
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(SimArtPalette.sky)
                .overlay {
                    HStack(spacing: 0) {
                        Spacer()
                        Rectangle().fill(Color.white).frame(width: 5)
                        Spacer()
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(SimArtPalette.sageMid.opacity(0.65), lineWidth: 5)
                )
                .frame(width: w * 0.72, height: h * 0.25)
                .position(x: w * 0.55, y: h * 0.27)

            SimPottedPlant(scale: max(0.55, w / 390))
                .position(x: w * 0.75, y: h * 0.38)

            // Moko sitting at the desk in a soft teal sweater.
            ZStack(alignment: .bottom) {
                MokoMascot(mood: mood, size: w * 0.46)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(red: 0.33, green: 0.55, blue: 0.56))
                    .frame(width: w * 0.25, height: h * 0.13)
                    .offset(y: -h * 0.02)
            }
            .offset(y: floatOffset)
            .position(x: w * 0.34, y: h * 0.49)

            // Study desk foreground with notebook.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .top) {
                    Rectangle()
                        .fill(SimArtPalette.woodLight)
                        .frame(height: h * 0.40)
                        .overlay(alignment: .top) {
                            Rectangle().fill(SimArtPalette.woodMid).frame(height: 8)
                        }
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white)
                        .frame(width: w * 0.22, height: 10)
                        .offset(x: -w * 0.10, y: -4)
                }
            }
        }
    }
}

struct OfficeChatSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.wallCream, SimArtPalette.wallSage.opacity(0.55)], startPoint: .top, endPoint: .bottom)

            // Arched accent panel + monstera plant.
            RoundedRectangle(cornerRadius: w * 0.22, style: .continuous)
                .fill(SimArtPalette.wallSage)
                .frame(width: w * 0.38, height: h * 0.38)
                .position(x: w * 0.22, y: h * 0.38)

            SimPottedPlant(scale: max(0.7, w / 340), leafColor: SimArtPalette.sageDark.opacity(0.75))
                .position(x: w * 0.22, y: h * 0.44)

            SimBotanicalFrame(width: w * 0.14, height: h * 0.09)
                .position(x: w * 0.83, y: h * 0.26)

            // Moko at the office desk.
            MokoMascot(mood: mood, size: w * 0.46)
                .offset(y: floatOffset)
                .position(x: w * 0.66, y: h * 0.47)

            // Desk and open silver laptop.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(SimArtPalette.woodLight)
                        .frame(height: h * 0.40)
                        .overlay(alignment: .top) {
                            Rectangle().fill(SimArtPalette.woodMid).frame(height: 8)
                        }
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(red: 0.85, green: 0.87, blue: 0.89))
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(Color.gray.opacity(0.35), lineWidth: 1.5)
                        )
                        .frame(width: w * 0.28, height: h * 0.11)
                        .offset(x: w * 0.18, y: -h * 0.07)
                }
            }
        }
    }
}

struct CafeTableSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.wallWarm, SimArtPalette.wallCream], startPoint: .top, endPoint: .bottom)

            // Floating wooden shelf with plants.
            RoundedRectangle(cornerRadius: 4)
                .fill(SimArtPalette.woodMid)
                .frame(width: w * 0.46, height: 7)
                .position(x: w * 0.68, y: h * 0.29)
            SimPottedPlant(scale: max(0.5, w / 420))
                .position(x: w * 0.56, y: h * 0.24)
            SimBotanicalFrame(width: w * 0.15, height: h * 0.10)
                .position(x: w * 0.22, y: h * 0.28)

            // Moko sitting across the cafe table.
            MokoMascot(mood: mood, size: w * 0.46)
                .offset(y: floatOffset)
                .position(x: w * 0.72, y: h * 0.49)

            // Round sage table with two warm mugs.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .top) {
                    Ellipse()
                        .fill(SimArtPalette.sageMid)
                        .frame(width: w * 1.15, height: h * 0.43)
                        .offset(y: h * 0.02)
                    HStack(spacing: w * 0.26) {
                        RoundedRectangle(cornerRadius: 5).fill(SimArtPalette.butter).frame(width: w * 0.10, height: w * 0.08)
                        RoundedRectangle(cornerRadius: 5).fill(Color.white).frame(width: w * 0.09, height: w * 0.07)
                    }
                    .offset(y: -w * 0.02)
                }
            }
        }
    }
}

struct KitchenSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            SimArtPalette.wallCream

            // Curtained window in the center.
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(SimArtPalette.sky)
                .overlay {
                    HStack {
                        RoundedRectangle(cornerRadius: 4).fill(SimArtPalette.wallSage).frame(width: w * 0.10)
                        Spacer()
                        RoundedRectangle(cornerRadius: 4).fill(SimArtPalette.wallSage).frame(width: w * 0.10)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(SimArtPalette.woodMid, lineWidth: 4)
                )
                .frame(width: w * 0.46, height: h * 0.23)
                .position(x: w * 0.42, y: h * 0.28)

            SimPottedPlant(scale: max(0.55, w / 390))
                .position(x: w * 0.13, y: h * 0.30)

            // Moko in a sage kitchen cardigan.
            ZStack(alignment: .bottom) {
                MokoMascot(mood: mood, size: w * 0.46)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(SimArtPalette.sageDark)
                    .frame(width: w * 0.25, height: h * 0.12)
                    .offset(y: -h * 0.02)
            }
            .offset(y: floatOffset)
            .position(x: w * 0.72, y: h * 0.48)

            // Kitchen wooden table with mint teapot.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .topLeading) {
                    Rectangle()
                        .fill(SimArtPalette.woodLight)
                        .frame(height: h * 0.40)
                        .overlay(alignment: .top) {
                            Rectangle().fill(SimArtPalette.woodMid).frame(height: 8)
                        }
                    Circle()
                        .fill(SimArtPalette.sageMid)
                        .frame(width: w * 0.12, height: w * 0.11)
                        .offset(x: w * 0.20, y: -w * 0.08)
                }
            }
        }
    }
}

struct LivingRoomSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            SimArtPalette.wallCream

            HStack(spacing: w * 0.04) {
                SimBotanicalFrame(width: w * 0.15, height: h * 0.10)
                SimBotanicalFrame(width: w * 0.13, height: h * 0.09)
            }
            .position(x: w * 0.42, y: h * 0.24)

            // Sofa & cushions.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color(red: 0.94, green: 0.92, blue: 0.87))
                        .frame(height: h * 0.46)
                    HStack(spacing: w * 0.04) {
                        RoundedRectangle(cornerRadius: 12).fill(SimArtPalette.sageDark).frame(width: w * 0.16, height: w * 0.16)
                        RoundedRectangle(cornerRadius: 12).fill(SimArtPalette.butter).frame(width: w * 0.15, height: w * 0.15)
                        Spacer()
                    }
                    .padding(.horizontal, w * 0.08)
                    .offset(y: -w * 0.05)
                }
            }

            // Moko sitting comfortably on the right side of the couch.
            MokoMascot(mood: mood, size: w * 0.48)
                .offset(y: floatOffset)
                .position(x: w * 0.70, y: h * 0.46)
        }
    }
}
