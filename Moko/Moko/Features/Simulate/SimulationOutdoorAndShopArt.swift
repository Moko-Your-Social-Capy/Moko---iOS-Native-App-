//
//  SimulationOutdoorAndShopArt.swift
//  Moko
//
//  Outdoor and shop illustrated scenes: Park Walk, Meadow Picnic,
//  Bookshop, Market Counter and Front Desk.
//

import SwiftUI

struct ParkTrailSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.wallCream, SimArtPalette.wallSage], startPoint: .top, endPoint: .bottom)

            // Soft canopy trees in the background.
            Group {
                Circle().fill(SimArtPalette.sageSoft).frame(width: w * 0.44).position(x: w * 0.15, y: h * 0.24)
                Circle().fill(SimArtPalette.sageMid.opacity(0.6)).frame(width: w * 0.48).position(x: w * 0.85, y: h * 0.26)
                Circle().fill(SimArtPalette.sageSoft.opacity(0.85)).frame(width: w * 0.36).position(x: w * 0.55, y: h * 0.20)
            }

            // Winding park path.
            Path { path in
                path.move(to: CGPoint(x: w * 0.28, y: h * 0.35))
                path.addQuadCurve(to: CGPoint(x: w * 0.10, y: h), control: CGPoint(x: w * 0.58, y: h * 0.55))
                path.addLine(to: CGPoint(x: w * 0.55, y: h))
                path.addQuadCurve(to: CGPoint(x: w * 0.35, y: h * 0.35), control: CGPoint(x: w * 0.72, y: h * 0.55))
                path.closeSubpath()
            }
            .fill(SimArtPalette.wallWarm)

            // Moko peeking cheerfully along the trail.
            MokoMascot(mood: mood, size: w * 0.38)
                .offset(y: floatOffset)
                .position(x: w * 0.50, y: h * 0.52)

            // Foreground bushes.
            HStack {
                Circle().fill(SimArtPalette.sageMid).frame(width: w * 0.36).offset(x: -w * 0.08, y: h * 0.16)
                Spacer()
                Circle().fill(SimArtPalette.sageDark.opacity(0.7)).frame(width: w * 0.32).offset(x: w * 0.08, y: h * 0.18)
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
    }
}

struct MeadowPicnicSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.sky, SimArtPalette.wallCream], startPoint: .top, endPoint: .bottom)

            // Warm sun.
            Circle()
                .fill(SimArtPalette.butter)
                .frame(width: w * 0.16, height: w * 0.16)
                .position(x: w * 0.76, y: h * 0.20)

            // Distant hills and calm lake.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .top) {
                    Rectangle().fill(SimArtPalette.wallSage).frame(height: h * 0.55)
                    Ellipse()
                        .fill(SimArtPalette.sky.opacity(0.85))
                        .frame(width: w * 0.7, height: h * 0.08)
                        .offset(x: w * 0.25, y: -h * 0.02)
                }
            }

            // Picnic basket.
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(SimArtPalette.woodMid)
                .frame(width: w * 0.17, height: w * 0.11)
                .position(x: w * 0.24, y: h * 0.56)

            // Moko waving in the sunny meadow.
            MokoMascot(mood: mood, size: w * 0.44)
                .offset(y: floatOffset)
                .position(x: w * 0.58, y: h * 0.50)
        }
    }
}

struct BookshopSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            SimArtPalette.wallCream

            // Round bookshop window.
            Circle()
                .fill(SimArtPalette.sky)
                .overlay(Circle().stroke(SimArtPalette.woodMid, lineWidth: 5))
                .frame(width: w * 0.22, height: w * 0.22)
                .position(x: w * 0.25, y: h * 0.22)

            // Tall wooden bookshelves packed with colorful spines.
            HStack(spacing: w * 0.16) {
                bookshelfColumn(width: w * 0.26, height: h * 0.62)
                bookshelfColumn(width: w * 0.42, height: h * 0.68)
            }
            .position(x: w * 0.52, y: h * 0.42)

            // Moko peeking happily from the aisle.
            MokoMascot(mood: mood, size: w * 0.42)
                .offset(y: floatOffset)
                .position(x: w * 0.34, y: h * 0.52)
        }
    }

    private func bookshelfColumn(width: CGFloat, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(SimArtPalette.woodLight)
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(SimArtPalette.woodMid, lineWidth: 4)
            )
            .overlay {
                VStack(spacing: height * 0.08) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<5, id: \.self) { col in
                                RoundedRectangle(cornerRadius: 2)
                                    .fill((row + col).isMultiple(of: 2) ? SimArtPalette.sageMid : SimArtPalette.pot.opacity(0.75))
                                    .frame(width: max(5, width * 0.12), height: height * 0.12)
                            }
                        }
                        Rectangle().fill(SimArtPalette.woodMid).frame(height: 4)
                    }
                }
                .padding(8)
            }
            .frame(width: width, height: height)
    }
}

struct MarketCounterSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.wallCream, SimArtPalette.wallWarm.opacity(0.65)], startPoint: .top, endPoint: .bottom)

            // Shop shelves on the left.
            VStack(spacing: h * 0.08) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(spacing: 2) {
                        HStack(spacing: 8) {
                            RoundedRectangle(cornerRadius: 3).fill(SimArtPalette.sageSoft).frame(width: w * 0.07, height: w * 0.09)
                            RoundedRectangle(cornerRadius: 3).fill(SimArtPalette.butter).frame(width: w * 0.06, height: w * 0.08)
                            RoundedRectangle(cornerRadius: 3).fill(SimArtPalette.pot.opacity(0.8)).frame(width: w * 0.07, height: w * 0.09)
                        }
                        RoundedRectangle(cornerRadius: 2).fill(SimArtPalette.woodMid).frame(width: w * 0.34, height: 5)
                    }
                }
            }
            .position(x: w * 0.22, y: h * 0.34)

            // Moko wearing shop apron behind the counter.
            ZStack(alignment: .bottom) {
                MokoMascot(mood: mood, size: w * 0.47)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(SimArtPalette.sageDark)
                    .frame(width: w * 0.24, height: h * 0.13)
                    .offset(y: -h * 0.02)
            }
            .offset(y: floatOffset)
            .position(x: w * 0.68, y: h * 0.48)

            // Market counter + canvas tote bag.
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
                        .fill(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(SimArtPalette.sageDark, lineWidth: 2)
                        )
                        .frame(width: w * 0.20, height: h * 0.11)
                        .offset(x: w * 0.22, y: -h * 0.07)
                }
            }
        }
    }
}

struct FrontDeskSceneLayer: View {
    let w: CGFloat
    let h: CGFloat
    let mood: MokoMood
    let floatOffset: CGFloat

    var body: some View {
        ZStack {
            LinearGradient(colors: [SimArtPalette.wallMint, SimArtPalette.wallCream], startPoint: .top, endPoint: .bottom)

            SimBotanicalFrame(width: w * 0.15, height: h * 0.10)
                .position(x: w * 0.18, y: h * 0.26)

            // Wall clock.
            Circle()
                .fill(Color.white)
                .overlay(Circle().stroke(SimArtPalette.woodMid, lineWidth: 3))
                .overlay {
                    Image(systemName: "clock")
                        .font(.system(size: max(12, w * 0.06), weight: .semibold))
                        .foregroundStyle(SimArtPalette.sageDark)
                }
                .frame(width: w * 0.14, height: w * 0.14)
                .position(x: w * 0.56, y: h * 0.22)

            SimPottedPlant(scale: max(0.65, w / 360), leafColor: SimArtPalette.sageDark.opacity(0.8))
                .position(x: w * 0.14, y: h * 0.49)

            // Moko receptionist.
            MokoMascot(mood: mood, size: w * 0.44)
                .offset(y: floatOffset)
                .position(x: w * 0.46, y: h * 0.49)

            // Front desk + monitor.
            VStack(spacing: 0) {
                Spacer()
                ZStack(alignment: .topTrailing) {
                    Rectangle()
                        .fill(SimArtPalette.woodLight)
                        .frame(height: h * 0.40)
                        .overlay(alignment: .top) {
                            Rectangle().fill(SimArtPalette.woodMid).frame(height: 8)
                        }
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .stroke(SimArtPalette.sageDark.opacity(0.5), lineWidth: 2)
                        )
                        .frame(width: w * 0.24, height: h * 0.11)
                        .offset(x: -w * 0.10, y: -h * 0.08)
                }
            }
        }
    }
}
