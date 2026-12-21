//
//  Components.swift
//  Moko
//
//  Every reusable Moko UI piece in one place: cards, backdrop, charts,
//  profile blocks, skeleton, auth field, loaders, Lottie helpers and the
//  completion/celebration effects. Merged from the former per-component
//  files so related views live side by side.
//

import Foundation
import SwiftUI
import Lottie
import ImageIO


// ==========================================================================
// MARK: - Decoded images
// ==========================================================================


/// Turns saved photo bytes back into a SwiftUI picture, or nil if the bytes are not a picture.
/// Images are decoded through ImageIO and handed to SwiftUI, so screens never need UIKit.
enum MokoImageDecoder {

    /// Rebuilds the picture from data that came from the camera or the photo library.
    static func image(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        // `scale` is in points, so a 1 means the image is already in point size.
        return cgImage
    }
}

// ==========================================================================
// MARK: - MokoComponents
// ==========================================================================



// MARK: - Flat card shell

private struct MokoCardModifier: ViewModifier {
    let fill: Color?
    let radius: CGFloat

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill ?? MokoColor.surface)
            }
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    /// Flat white card without a border or shadow. `lift` stays for old call sites.
    func mokoCard(fill: Color? = nil,
                  radius: CGFloat = MokoLayout.Radius.card,
                  lift: Bool = true) -> some View {
        modifier(MokoCardModifier(fill: fill, radius: radius))
    }
}

// MARK: - Background (§5)

/// Plain white page background used across the app.
struct MokoBackdrop: View {
    var body: some View {
        MokoColor.surface
    }
}

struct MokoHandwrittenRevealText: View {
    let text: String
    let size: CGFloat
    let color: Color

    // The phone setting shows the complete word without motion when needed.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // This reveals the readable handwritten word from left to right.
    @State private var progress: CGFloat = 0

    var body: some View {
        Text(text)
            .font(.custom("Noteworthy-Bold", size: size, relativeTo: .largeTitle))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .mask(HandwritingRevealMask(progress: progress))
            .accessibilityLabel(text)
            // .task starts the visible reveal once the word is on screen.
            .task(id: reduceMotion) {
                if reduceMotion {
                    progress = 1
                    return
                }

                progress = 0
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
                withAnimation(MokoMotion.handwritingDraw) {
                    progress = 1
                }
            }
    }
}

private struct HandwritingRevealMask: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let visibleWidth = rect.width * min(max(progress, 0), 1)
        return Path(CGRect(x: rect.minX, y: rect.minY, width: visibleWidth, height: rect.height))
    }
}

/// Five overlapping rounded lobes on a 10pt trunk. Explicitly not a mushroom:
/// no cap, no gills, no dome — line art only.
struct VectorBushShape: Shape {
    private let design = CGSize(width: 310, height: 200)

    func path(in rect: CGRect) -> Path {
        let scale = rect.width / design.width
        var path = Path()

        // Trunk: two open rails, 10pt apart, bleeding off the bottom edge.
        path.move(to: CGPoint(x: 150, y: 200))
        path.addLine(to: CGPoint(x: 150, y: 128))
        path.move(to: CGPoint(x: 160, y: 200))
        path.addLine(to: CGPoint(x: 160, y: 128))

        // Lobes: equal-radius circles, staggered heights, widest 62pt.
        let lobes: [(x: CGFloat, radius: CGFloat, lift: CGFloat)] = [
            (28, 22, 4),
            (82, 27, -4),
            (140, 31, -8),
            (196, 26, -2),
            (246, 19, 6)
        ]

        for lobe in lobes {
            let centerY = 130 - lobe.radius + lobe.lift
            let frame = CGRect(x: lobe.x - lobe.radius,
                               y: centerY - lobe.radius,
                               width: lobe.radius * 2,
                               height: lobe.radius * 2)
            path.addEllipse(in: frame)
        }

        return path.applying(
            CGAffineTransform(scaleX: scale, y: scale)
                .concatenating(
                    CGAffineTransform(translationX: rect.minX, y: rect.maxY - design.height * scale)
                )
        )
    }
}

/// Almond lens 96×44 with a central vein and three paired side veins at 35°.
struct VectorLeafShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        let midY = h / 2
        let gap: CGFloat = 2

        var path = Path()

        // Lens: two mirrored quadratics.
        path.move(to: CGPoint(x: 0, y: midY))
        path.addQuadCurve(to: CGPoint(x: w, y: midY),
                          control: CGPoint(x: w * 0.5, y: -h * 0.32))
        path.addQuadCurve(to: CGPoint(x: 0, y: midY),
                          control: CGPoint(x: w * 0.5, y: h * 1.32))

        // Central vein, stopping 2pt short of each terminal.
        path.move(to: CGPoint(x: gap * 2, y: midY))
        path.addLine(to: CGPoint(x: w - gap * 2, y: midY))

        // Three paired side veins at 35°.
        let radians: CGFloat = 35 * .pi / 180
        let slope = tan(radians)
        for step in 1...3 {
            let x = w * CGFloat(step) / 4
            let reach = h * 0.30
            let dx = reach / slope

            path.move(to: CGPoint(x: x, y: midY))
            path.addLine(to: CGPoint(x: x + dx, y: midY - reach))

            path.move(to: CGPoint(x: x, y: midY))
            path.addLine(to: CGPoint(x: x + dx, y: midY + reach))
        }

        return path.applying(
            CGAffineTransform(translationX: rect.minX, y: rect.minY)
        )
    }
}

// MARK: - Control/Slide (§6.4)

/// What the slider is doing right now.
/// idle = untouched, dragging = finger on it, ready = far enough to finish,
/// completing = finished and playing the end animation.
private enum SlideState {
    case idle, dragging, ready, completing
}

/// Track 54, knob 46 inset 4, five states, rubber-band ends, 10% a11y steps.
struct MokoSlideControl: View {
    let label: String
    let onComplete: () -> Void

    // The phone setting "Reduce Motion". If it is on, we skip the bouncy animations.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // How far (in points) the round knob has moved to the right.
    @State private var travel: CGFloat = 0
    // Where the knob was when the finger first touched it.
    @State private var dragStart: CGFloat = 0
    // Which step of the slide we are in (see SlideState above).
    @State private var state: SlideState = .idle
    // True for a moment when the slide finishes, so the track flashes lighter.
    @State private var flashToTint = false
    // Flips on and off forever to make the idle track gently "breathe".
    @State private var breath = false
    // Remembers the last buzz position so we only buzz once per step.
    @State private var lastHapticStep = 0
    // Counters that drive the slider's haptics through SwiftUI's sensoryFeedback.
    @State private var lightTick = 0
    @State private var mediumTick = 0
    @State private var successTick = 0

    private var trackHeight: CGFloat { MokoLayout.Control.trackHeight }
    private var knobSize: CGFloat { MokoLayout.Control.knob }
    private var knobInset: CGFloat { MokoLayout.Control.knobInset }

    var body: some View {
        GeometryReader { geo in
            let maxTravel = max(1, geo.size.width - knobSize - knobInset * 2)

            track(maxTravel: maxTravel)
                .overlay(alignment: .leading) {
                    knob
                        .offset(x: knobInset + travel)
                }
                .contentShape(Capsule())
                .gesture(dragGesture(maxTravel: maxTravel))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
                .accessibilityValue("\(Int((min(travel, maxTravel) / maxTravel) * 100)) percent")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { direction in
                    adjust(direction, maxTravel: maxTravel)
                }
                .accessibilityAction(named: Text("Complete")) {
                    complete(maxTravel: maxTravel)
                }
                // Runs once when the slider shows up and starts the idle "breathing" glow.
                .onAppear(perform: startBreathing)
        }
        .frame(height: trackHeight)
        // Haptics ride on SwiftUI triggers instead of UIKit generators.
        .sensoryFeedback(.impact(weight: .light), trigger: lightTick)
        .sensoryFeedback(.impact(weight: .medium), trigger: mediumTick)
        .sensoryFeedback(.success, trigger: successTick)
    }

    // MARK: Layers

    private func track(maxTravel: CGFloat) -> some View {
        ZStack(alignment: .leading) {
            Capsule()
                .fill(flashToTint ? MokoColor.skyTint : MokoColor.sky)

            // Fill behind the knob while it moves.
            Rectangle()
                .fill(Color.black.opacity(state == .idle ? 0 : 0.10))
                .frame(width: knobInset + travel + knobSize)

            Text(label)
                .mokoText(MokoFont.Typeface.slider)
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .opacity(labelOpacity(maxTravel: maxTravel))
                .allowsHitTesting(false)

            HStack(spacing: 2) {
                ForEach(0..<3, id: \.self) { _ in
                    Image(systemName: "chevron.right")
                        .font(.system(size: MokoLayout.Control.chevronSize, weight: .bold))
                }
            }
            .foregroundStyle(Color.white.opacity(0.35))
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.trailing, MokoLayout.Space.s3)
            .opacity(state == .dragging || state == .ready ? 1 : 0)
            .allowsHitTesting(false)

            // Inset top highlight.
            Capsule()
                .strokeBorder(Color.white.opacity(0.18), lineWidth: MokoLayout.Line.hair)
        }
        .frame(height: trackHeight)
        .clipShape(Capsule())
        .overlay {
            // Idle breath: 0 → 6% white over 2.4s.
            Capsule()
                .fill(Color.white.opacity(breath ? 0.06 : 0))
                .allowsHitTesting(false)
        }
    }

    private var knob: some View {
        ZStack {
            Circle()
                .fill(MokoColor.surface)
                .frame(width: knobSize, height: knobSize)
                .overlay {
                    Circle()
                        .strokeBorder(MokoColor.night.opacity(0.10),
                                      lineWidth: MokoLayout.Line.hair)
                }

            Image(systemName: isGlyphChecked ? "checkmark" : "arrow.right")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(MokoColor.sky)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
        }
        .frame(width: knobSize, height: knobSize)
        .animation(MokoMotion.glyphSwap, value: isGlyphChecked)
        .accessibilityHidden(true)
    }

    private var isGlyphChecked: Bool {
        state == .ready || state == .completing
    }

    // MARK: Behaviour

    private func dragGesture(maxTravel: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard state != .completing else { return }

                if state == .idle {
                    state = .dragging
                    dragStart = min(travel, maxTravel)
                    lightTick += 1
                }

                let raw = dragStart + value.translation.width
                travel = rubberBanded(raw, maxTravel: maxTravel)

                let reached = travel >= maxTravel * MokoLayout.Control.completionThreshold
                if reached {
                    if state != .ready {
                        state = .ready
                        mediumTick += 1
                    }
                } else if state == .ready {
                    state = .dragging
                }

                tickHaptics(every: 44)
            }
            .onEnded { _ in
                guard state != .completing else { return }

                if travel >= maxTravel * MokoLayout.Control.completionThreshold {
                    complete(maxTravel: maxTravel)
                } else {
                    state = .idle
                    lastHapticStep = 0
                    withAnimation(reduceMotion ? nil : MokoMotion.snapBack) {
                        travel = 0
                    }
                }
            }
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection, maxTravel: CGFloat) {
        guard state != .completing else { return }

        let step = maxTravel * 0.10
        switch direction {
        case .increment:
            travel = min(maxTravel, travel + step)
        case .decrement:
            travel = max(0, travel - step)
        @unknown default:
            return
        }

        state = travel >= maxTravel * MokoLayout.Control.completionThreshold ? .ready : .dragging

        if state == .ready {
            complete(maxTravel: maxTravel)
        }
    }

    private func complete(maxTravel: CGFloat) {
        guard state != .completing else { return }
        state = .completing
        successTick += 1

        withAnimation(reduceMotion ? nil : MokoMotion.snapToEnd) {
            travel = maxTravel
        }

        guard !reduceMotion else {
            onComplete()
            return
        }

        // Track flashes accent → tint → accent over 240ms, then the card swaps.
        // `Task` lets us wait without freezing the screen; `Task.sleep` is the wait.
        Task {
            withAnimation(MokoMotion.flash) { flashToTint = true }
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(MokoMotion.flash) { flashToTint = false }
            try? await Task.sleep(for: .milliseconds(120))
            onComplete()
        }
    }

    /// Past either end the knob only moves 15% as far as the finger,
    /// so it feels like stretching a rubber band.
    private func rubberBanded(_ raw: CGFloat, maxTravel: CGFloat) -> CGFloat {
        if raw < 0 { return raw * 0.15 }
        if raw > maxTravel { return maxTravel + (raw - maxTravel) * 0.15 }
        return raw
    }

    private func labelOpacity(maxTravel: CGFloat) -> Double {
        let progress = min(travel, maxTravel) / maxTravel
        // Fades across 45–60% of the drag.
        let fade = (progress - 0.45) / 0.15
        return Double(1 - min(max(fade, 0), 1))
    }

    /// Gives a light buzz every `step` points so the drag feels like a ratchet.
    private func tickHaptics(every step: CGFloat) {
        let index = Int(travel / step)
        guard index != lastHapticStep else { return }
        lastHapticStep = index
        lightTick += 1
    }

    /// Starts a slow glow that repeats forever while the slider is waiting.
    private func startBreathing() {
        guard !reduceMotion else { return }
        withAnimation(MokoMotion.breath.repeatForever(autoreverses: true)) {
            breath = true
        }
    }
}

// MARK: - Control/Radar (§6.5)

/// Four axes on a 45° diamond, three rings at 33/66/100%, violet at 35%.
struct MokoRadarChart: View {
    var scores: InsightsScores = .zero

    private let ringFactors: [CGFloat] = [0.33, 0.66, 1.0]

    var body: some View {
        GeometryReader { geo in
            let radius = min(geo.size.width, geo.size.height) / 2 - MokoLayout.Line.data
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)

            ZStack {
                // Outer/inner rings use different theme chart colors for a 2-3 color look.
                ForEach(Array(ringFactors.enumerated()), id: \.offset) { idx, factor in
                    diamond(center: center, radius: radius * factor)
                        .stroke(idx == ringFactors.count - 1 ? MokoColor.sky : MokoColor.skyTint, lineWidth: MokoLayout.Line.data)
                }

                axes(center: center, radius: radius)
                    .stroke(MokoColor.skyTint, lineWidth: MokoLayout.Line.data)

                dataPolygon(center: center, radius: radius)
                    .fill(MokoColor.sky.opacity(0.28))

                dataPolygon(center: center, radius: radius)
                    .stroke(MokoColor.nightMuted,
                            style: StrokeStyle(lineWidth: MokoLayout.Line.data, lineJoin: .round))

                ForEach(Array(vertexPoints(center: center, radius: radius).enumerated()), id: \.offset) { idx, point in
                    // Vertex dots cycle theme chart colors so the graph shows 2-3 colors.
                    let dotColors = [MokoColor.nightMuted, MokoColor.sky, MokoColor.sunshine, MokoColor.nightMuted]
                    Circle()
                        .fill(dotColors[idx % dotColors.count])
                        .frame(width: 4, height: 4)
                        .position(point)
                }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Insights radar chart")
    }

    // Top = courage, right = presence, bottom = warmth, left = clarity.
    private func values() -> [Double] {
        [scores.courage, scores.presence, scores.warmth, scores.clarity]
    }

    private func vertexPoints(center: CGPoint, radius: CGFloat) -> [CGPoint] {
        let ratios = values().map { max(0, min(100, $0)) / 100 }
        return [
            CGPoint(x: center.x, y: center.y - radius * ratios[0]),
            CGPoint(x: center.x + radius * ratios[1], y: center.y),
            CGPoint(x: center.x, y: center.y + radius * ratios[2]),
            CGPoint(x: center.x - radius * ratios[3], y: center.y)
        ]
    }

    /// One diamond-shaped ring of the background grid.
    private func diamond(center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        path.addLine(to: CGPoint(x: center.x - radius, y: center.y))
        path.closeSubpath()
        return path
    }

    private func axes(center: CGPoint, radius: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: center.x, y: center.y - radius))
        path.addLine(to: CGPoint(x: center.x, y: center.y + radius))
        path.move(to: CGPoint(x: center.x - radius, y: center.y))
        path.addLine(to: CGPoint(x: center.x + radius, y: center.y))
        return path
    }

    /// The filled violet shape that shows the four scores.
    private func dataPolygon(center: CGPoint, radius: CGFloat) -> Path {
        let points = vertexPoints(center: center, radius: radius)
        var path = Path()
        path.move(to: points[0])
        for point in points.dropFirst() {
            path.addLine(to: point)
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Control/Bars (§6.6)

/// 8pt-gap bars, 6pt wide, 3pt radius, ascending opacity, last bar deep +2pt.
struct MokoBarChart: View {
    var values: [Double]

    private let barWidth: CGFloat = 6
    private let gap: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let peak = max(values.max() ?? 0, 1)
            let count = max(values.count, 1)

            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    let isLast = index == count - 1
                    let emphasis: CGFloat = isLast ? 2 : 0
                    // Mix 2-3 theme chart colors so each theme's graph feels distinct.
                    let fillColor: Color = isLast ? MokoColor.nightMuted : (index % 2 == 0 ? MokoColor.sky : MokoColor.sunshine)

                    RoundedRectangle(cornerRadius: barWidth / 2, style: .continuous)
                        .fill(fillColor)
                        .opacity(isLast ? 1 : max(0.55, opacity(at: index, of: count)))
                        .frame(width: barWidth,
                               height: barHeight(value, peak: peak, available: geo.size.height) + emphasis)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .accessibilityElement()
        .accessibilityLabel("Calm down minutes for recent days")
    }

    /// Older bars are fainter, newer bars are stronger (45% → 90%).
    private func opacity(at index: Int, of count: Int) -> Double {
        guard count > 1 else { return 0.7 }
        return 0.45 + (0.45 * Double(index) / Double(count - 1))
    }

    /// Bar height compared with the tallest bar. Empty days still get a 4pt stub.
    private func barHeight(_ value: Double, peak: Double, available: CGFloat) -> CGFloat {
        guard value > 0 else { return 4 }
        return max(4, available * CGFloat(value / peak))
    }
}

// ==========================================================================
// MARK: - MokoProfileComponents
// ==========================================================================



/// Component-internal metrics. Not screen tokens: they describe one view's
/// construction, not a design decision the rest of the app shares.
private enum Metric {
    static let navButton: CGFloat = 48
    static let navInset: CGFloat = 18
    static let levelChipHeight: CGFloat = 32
    static let levelChipInset: CGFloat = 14
    static let statPlate: CGFloat = 36
    static let statFill: CGFloat = 14
    static let chipPlate: CGFloat = 40
    static let settingPlate: CGFloat = 40
    static let settingPlateRadius: CGFloat = 12
    static let weekBarHeight: CGFloat = 66
    static let weekBarRadius: CGFloat = 5
    static let weekBarGap: CGFloat = 9
}

// MARK: - Hero (§3)

/// A flat Sky header with an avatar that peeks over its bottom edge.
struct MokoProfileHero<Avatar: View>: View {
    let title: String
    let onClose: () -> Void
    let onOverflow: () -> Void
    /// Height of the hero gradient band. Defaults to `MokoLayout.Size.hero`; use
    /// `heroLarge` for the bigger, brighter profile section.
    var height: CGFloat = MokoLayout.Size.hero
    /// Size of the avatar that overlaps the hero's bottom edge.
    var avatarSize: CGFloat = MokoLayout.Size.avatarLarge
    // @ViewBuilder lets the caller pass in any view (here, the avatar) using `{ ... }`.
    @ViewBuilder var avatar: () -> Avatar

    var body: some View {
        ZStack {
            MokoColor.sky
        }
        .frame(height: height)
        .clipShape(
            UnevenRoundedRectangle(
                bottomLeadingRadius: MokoLayout.Radius.hero,
                bottomTrailingRadius: MokoLayout.Radius.hero,
                style: .continuous
            )
        )
        .overlay(alignment: .top) { navigationRow }
        .overlay(alignment: .bottom) {
            // Push the avatar down by half its height so it sits on the hero's bottom edge.
            avatar()
                .offset(y: avatarSize / 2)
        }
    }

    private var navigationRow: some View {
        HStack(spacing: MokoLayout.Space.s2) {
            circleButton(symbol: "xmark", action: onClose, label: "Close profile")

            Spacer(minLength: 0)

            Text(title)
                .mokoText(MokoFont.Typeface.cardTitle)
                .foregroundStyle(MokoColor.night)

            Spacer(minLength: 0)

            circleButton(symbol: "ellipsis", action: onOverflow, label: "Edit profile")
        }
        .padding(.horizontal, Metric.navInset)
        .padding(.top, MokoLayout.Space.s2)
    }

    private func circleButton(symbol: String,
                              action: @escaping () -> Void,
                              label: String) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(MokoColor.night)
                .frame(width: Metric.navButton, height: Metric.navButton)
                .background(MokoColor.skyTint, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Avatar

/// The round profile picture: the user's photo, or Moko wearing the costume for their level.
struct MokoProfileAvatar: View {
    let level: Int
    let photoData: Data?
    /// Size of the circle. Defaults to the regular avatar size; use
    /// `avatarExtraLarge` for the bigger, brighter profile hero.
    var size: CGFloat = MokoLayout.Size.avatarLarge

    var body: some View {
        ZStack {
            Circle()
                .fill(MokoColor.sunshineTint)

            MokoCostumeAvatar(level: level,
                              photoData: photoData,
                              size: size,
                              background: .clear,
                              ring: nil)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .padding(2)
        .background(Circle().fill(MokoColor.night))
    }
}

// MARK: - Identity

/// The level pill under the name: sparkles + short badge label on a floating
/// white capsule. It is the only element on the canvas allowed to float free of
/// a card, so its shadow is the near lift rather than the two-layer card lift.
struct MokoLevelChip: View {
    let level: Int

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.caption.weight(.bold))

            Text("Level \(level)")
                .font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(MokoColor.night)
        .padding(.horizontal, Metric.levelChipInset)
        .frame(minHeight: Metric.levelChipHeight)
        .background(MokoColor.skyTint, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Level \(level)")
    }
}

/// Big XP number with a full-width bar that explains how close the next level is.
struct MokoLevelProgressCard: View {
    /// Final XP total, used for the spoken accessibility value.
    let xp: Int
    /// XP shown right now. It counts up from zero when Profile opens.
    let displayXP: Int
    /// The level the XP total belongs to.
    let level: Int
    /// XP inside the current level, also counting up.
    let displayLevelXP: Int
    /// XP needed to finish one level.
    let xpPerLevel: Int

    // How much of the current level is complete, kept between 0 and 1.
    private var progress: Double {
        guard xpPerLevel > 0 else { return 0 }
        return min(max(Double(displayLevelXP) / Double(xpPerLevel), 0), 1)
    }

    // XP still needed for the next level.
    private var remainingXP: Int {
        max(0, xpPerLevel - displayLevelXP)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.s3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                // The big number is the total XP, and it counts up with the rest of Profile.
                Text(displayXP.formatted())
                    .font(.system(size: 54, weight: .bold, design: .rounded))
                    .foregroundStyle(MokoColor.nightMuted)
                    .contentTransition(.numericText(value: Double(displayXP)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel("\(xp) total XP")

                Text("XP")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

                Spacer(minLength: MokoLayout.Space.s2)

                MokoLevelChip(level: level)
            }

            // A full-width track shows the whole 400 XP journey, not a short preview.
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(MokoColor.sky.opacity(0.2))

                    Capsule()
                        .fill(MokoColor.nightMuted)
                        .frame(width: max(8, proxy.size.width * progress))
                }
            }
            .frame(height: 12)
            .animation(MokoMotion.tap, value: displayLevelXP)
            .accessibilityElement()
            .accessibilityLabel("Level \(level) progress")
            .accessibilityValue("\(displayLevelXP) of \(xpPerLevel) XP")

            HStack(alignment: .firstTextBaseline) {
                Text("\(displayLevelXP) / \(xpPerLevel) XP")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

                Spacer(minLength: MokoLayout.Space.s2)

                Text(remainingXP == 0
                     ? "Ready for Level \(level + 1)"
                     : "\(remainingXP) XP to Level \(level + 1)")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(MokoLayout.Space.profileCard)
        .mokoCard(fill: MokoColor.surface)
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Stats (§5)

/// The data for one small stat tile (for example "12 Quests").
struct MokoStat: Identifiable {
    let id: Int
    let symbol: String
    let value: String
    let label: String
    /// Plate the icon sits on, and the ink it is drawn in.
    let plate: Color
    let tint: Color
    let fill: Color
    /// Optional action when the stat is tapped
    var action: (() -> Void)? = nil
}

/// Stat tiles wrap onto another row when larger text needs more room.
struct MokoStatsRow: View {
    let tiles: [MokoStat]
    // Accessibility text gets a full-width card rather than a squeezed column.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var columns: [GridItem] {
        dynamicTypeSize.isAccessibilitySize
            ? [GridItem(.flexible())]
            : [GridItem(.adaptive(minimum: 104), spacing: MokoLayout.Space.s3)]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: MokoLayout.Space.s3) {
            ForEach(tiles) { tile in
                MokoStatTile(stat: tile)
            }
        }
    }
}

private struct MokoStatTile: View {
    let stat: MokoStat
    // The icon's backing grows with its symbol when larger text is selected.
    @ScaledMetric(relativeTo: .body) private var iconSize = Metric.statPlate

    var body: some View {
        Group {
            if let action = stat.action {
                Button(action: action) { tileContent }
                    .buttonStyle(.plain)
            } else {
                tileContent
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(stat.value), \(stat.label)")
        .accessibilityHint(stat.action != nil ? "Opens streak details" : "")
        .accessibilityAddTraits(stat.action != nil ? .isButton : [])
    }

    private var tileContent: some View {
        VStack(alignment: .leading, spacing: MokoLayout.Space.s1) {
            HStack(alignment: .top) {
                Image(systemName: stat.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(stat.tint)
                    .frame(width: iconSize, height: iconSize)
                    .background(stat.plate, in: Circle())
                Spacer()
                // Chevron makes tappable streak card discoverable.
                if stat.action != nil {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(MokoColor.nightMuted)
                        .accessibilityHidden(true)
                }
            }
            .padding(.bottom, 5)

            Text(stat.value)
                .font(.title2.weight(.bold))
                .foregroundStyle(MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)

            Text(stat.label)
                .font(.footnote)
                .foregroundStyle(MokoColor.nightMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .topLeading)
        .padding(Metric.statFill)
        .mokoCard(fill: stat.fill, radius: MokoLayout.Radius.tile)
        .overlay {
            if stat.action != nil {
                RoundedRectangle(cornerRadius: MokoLayout.Radius.tile, style: .continuous)
                    .stroke(MokoColor.tangerine.opacity(0.16), lineWidth: 1)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: MokoLayout.Radius.tile, style: .continuous))
    }
}

// MARK: - Segmented (§6)

/// A small pill-style tab picker (for example Week / Month).
struct MokoSegmented: View {
    let titles: [String]
    // @Binding means the parent owns `selection`; we only read and change it.
    @Binding var selection: Int
    // The phone setting "Reduce Motion". If it is on, the switch happens without animation.
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                Button {
                    withAnimation(reduceMotion ? nil : .snappy) { selection = index }
                } label: {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == index
                                         ? MokoColor.night
                                         : MokoColor.nightMuted)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background {
                            if selection == index {
                                Capsule()
                                    .fill(MokoColor.tangerine)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isButton)
                .accessibilityAddTraits(selection == index ? .isSelected : [])
            }
        }
        .padding(3)
        .background(MokoColor.skyTint,
                    in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(MokoColor.skyTint, lineWidth: 1)
        )
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Week bars (§6)

/// XP/activity bars for Profile "My Journey" graph. Uses theme chart tokens for light/dark.
struct MokoWeekBars: View {
    /// The bar gap, exposed so an axis row can align to the same columns.
    static let spacing = Metric.weekBarGap

    /// Normalised heights, 0…1, oldest first.
    let values: [Double]
    /// Index drawn solid instead of hatched.
    let peak: Int
    var barHeight: CGFloat = Metric.weekBarHeight


    var body: some View {
        VStack(spacing: 6) {
            // Subtle gridlines improve readability without clutter.
            ZStack(alignment: .bottom) {
                VStack {
                    ForEach(0..<3, id: \.self) { _ in
                        Rectangle()
                            .fill(MokoColor.skyTint.opacity(0.5))
                            .frame(height: 1)
                        Spacer()
                    }
                }
                .frame(height: barHeight)

                HStack(alignment: .bottom, spacing: Self.spacing) {
                    ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                        bar(isPeak: index == peak, value: value)
                            .frame(maxWidth: .infinity)
                            .frame(height: max(value > 0.001 ? 8 : 4, barHeight * value), alignment: .bottom)
                    }
                }
                .frame(height: barHeight, alignment: .bottom)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Experience points over time")
    }

    @ViewBuilder
    private func bar(isPeak: Bool, value: Double) -> some View {
        let base = RoundedRectangle(cornerRadius: Metric.weekBarRadius, style: .continuous)
        if isPeak {
            base
                .fill(MokoColor.nightMuted)
        } else {
            base
                .fill(MokoColor.sky.opacity(0.35))
                .overlay {
                    base.stroke(MokoColor.sky.opacity(0.45), lineWidth: 1)
                }
        }
    }
}

// MARK: - Achievement chip (§7)

/// One achievement badge. Locked badges are greyed out and show a lock icon.
struct MokoAchievementChip: View {
    let symbol: String
    let title: String
    let plate: Color
    let tint: Color
    let locked: Bool
    // Keep the badge symbol and its backing in step with the text size.
    @ScaledMetric(relativeTo: .body) private var iconSize = Metric.chipPlate

    var body: some View {
        VStack(spacing: MokoLayout.Space.s2) {
            Image(systemName: locked ? "lock" : symbol)
                .font(.title2.weight(.semibold))
                .foregroundStyle(locked ? MokoColor.nightMuted : tint)
                .frame(width: iconSize, height: iconSize)
                .background(locked ? MokoColor.skyTint : plate, in: Circle())

            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(locked ? MokoColor.nightMuted : MokoColor.night)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 88)
        .padding(MokoLayout.Space.s3)
        .mokoCard(fill: locked ? MokoColor.skyTint : MokoColor.surface,
                  radius: MokoLayout.Radius.chip,
                  lift: !locked)
    }
}

/// One readable icon-and-title style for Profile cards and native Settings rows.
struct MokoSettingsLabelStyle: LabelStyle {
    var isDestructive = false
    // Larger text gets a larger icon plate without squeezing the label.
    @ScaledMetric(relativeTo: .body) private var iconSize = Metric.settingPlate

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: MokoLayout.Space.s4) {
            configuration.icon
                .font(.title3.weight(.semibold))
                .foregroundStyle(isDestructive ? MokoColor.error : MokoColor.tangerine)
                .frame(width: iconSize, height: iconSize)
                .background(
                    isDestructive ? MokoColor.error.opacity(0.12) : MokoColor.skyTint,
                    in: RoundedRectangle(cornerRadius: Metric.settingPlateRadius, style: .continuous)
                )
                .accessibilityHidden(true)

            configuration.title
                .font(.headline)
                .foregroundStyle(isDestructive ? MokoColor.error : MokoColor.night)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, MokoLayout.Space.s1)
    }
}

// MARK: - Setting row (§8)

/// One tappable settings row: icon, title and a ">" arrow.
struct MokoSettingRow: View {
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: MokoLayout.Space.s3) {
            Label(title, systemImage: symbol)
                .labelStyle(MokoSettingsLabelStyle())

            Spacer(minLength: MokoLayout.Space.s2)

            Image(systemName: "chevron.right")
                .font(.body.weight(.semibold))
                .foregroundStyle(MokoColor.nightMuted)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, MokoLayout.Space.s4)
        .padding(.vertical, MokoLayout.Space.s2)
        .frame(minHeight: 72)
        .contentShape(Rectangle())
    }
}

// ==========================================================================
// MARK: - MokoSkeletonView
// ==========================================================================


struct MokoSkeletonView: View {
    var style: MokoTextStyle = MokoFont.Typeface.body
    var lines: Int = 2
    var cornerRadius: CGFloat = MokoLayout.Radius.card

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false

    var body: some View {
        VStack(alignment: .leading, spacing: style.size * 0.3) {
            ForEach(0..<max(1, lines)) { _ in
                RoundedRectangle(cornerRadius: min(cornerRadius, style.leading * 0.35), style: .continuous)
                    .fill(MokoColor.surface.opacity(0.55))
                    .frame(height: style.leading, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isVisible)
        .onAppear {
            if reduceMotion {
                isVisible = true
            } else {
                withAnimation(.easeInOut(duration: 0.2)) {
                    isVisible = true
                }
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview {
    MokoSkeletonView(style: MokoFont.Typeface.body, lines: 2)
}

// ==========================================================================
// MARK: - MokoAuthField
// ==========================================================================


struct MokoAuthField: View {
    /// SF Symbol shown on the left, e.g. "envelope.fill".
    let icon: String
    /// Grey hint text shown before anything is typed.
    let placeholder: String
    /// The text the user types.
    @Binding var text: String
    /// True for a password field, so the letters are hidden.
    var isSecure = false
    /// True while the app is asking the backend to sign the user in.
    var isBusy = false

    // True while this field has the cursor, used to darken the outline.
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 12) {
            // Small picture so the field is readable at a glance.
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(MokoColor.night.opacity(0.55))
                .frame(width: 20)

            // The real input. SecureField hides the letters.
            Group {
                if isSecure {
                    SecureField(placeholder, text: $text)
                } else {
                    TextField(placeholder, text: $text)
                }
            }
            .font(.system(size: 16, weight: .medium, design: .rounded))
            .foregroundStyle(MokoColor.night)
            .keyboardType(icon == "envelope.fill" ? .emailAddress : .default)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($isFocused)
            .disabled(isBusy)
        }
        .padding(.horizontal, 18)
        .frame(height: 56)
        .background(.white, in: Capsule())
        .overlay {
            // The outline gets darker while the user is typing here.
            Capsule().strokeBorder(
                isFocused ? MokoColor.night.opacity(0.7) : MokoColor.skyTint,
                lineWidth: 1.5
            )
        }
        .animation(.easeOut(duration: 0.2), value: isFocused)
    }
}

#Preview {
    VStack(spacing: 12) {
        MokoAuthField(icon: "envelope.fill", placeholder: "you@example.com", text: .constant(""))
        MokoAuthField(icon: "lock.fill", placeholder: "Password", text: .constant(""), isSecure: true)
    }
    .padding()
    .background(MokoColor.skyTint)
}

// ==========================================================================
// MARK: - MokoInlineLoader
// ==========================================================================


/// Small inline loading indicator using the supplied `loading.json` Lottie animation.
/// Use for localized async operations (cards, sheets, fields) — not for full screens.
struct MokoInlineLoader: View {
    // Size of the loader; adapts to different component contexts.
    var size: CGFloat = 44
    // Optional tint override; when nil uses the active theme's primary/accent.
    var tint: Color? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if reduceMotion {
                ProgressView()
                    .tint(tint ?? MokoColor.sky)
                    .scaleEffect(max(0.6, size / 44))
            } else if let animation = MokoAnimationManager.shared.inlineLoader ?? MokoAnimationAssets.inlineLoaderAnimation {
                LottieView(animation: animation)
                    .configure { view in
                        view.loopMode = .loop
                        view.backgroundBehavior = .pauseAndRestore
                        view.shouldRasterizeWhenIdle = true
                    }
                    .play()
                    .colorMultiply(tint ?? MokoColor.sky)
            } else {
                ProgressView()
                    .tint(tint ?? MokoColor.sky)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel("Loading")
    }
}

// ==========================================================================
// MARK: - MokoFullScreenLoader
// ==========================================================================


/// Full-screen loading experience shown while the app or a large library loads.
/// Uses the native `MokoLoadingView` (mascot + pulsing dots), not a web view.
struct MokoFullScreenLoader: View {
    var message: String? = nil

    var body: some View {
        MokoLoadingView(message: message)
    }
}

// ==========================================================================
// MARK: - MokoLoadingView
// ==========================================================================


// MARK: - Loading screen

/// Full-screen loading animation showing the SVG capybara with waving and pulsing dots.
/// Displays immediately without zoom effects - just shows the full SVG from the start.
struct MokoLoadingView: View {

    var message: String? = "Getting things ready…"

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var idle = false                // waving / bobbing

    @State private var showDots = false

    private let side: CGFloat = 260

    var body: some View {

        GeometryReader { geo in

            let screen = geo.size

            ZStack {

                MokoColor.surface

                MokoCapybara(faceOpacity: 1, isIdle: idle)
                    .frame(width: side, height: side)
                    .position(x: screen.width / 2, y: screen.height / 2 - 60)

                VStack(spacing: 18) {

                    HStack(spacing: 10) {

                        ForEach(0..<3, id: \.self) { index in

                            PulsingDot(delay: Double(index) * 0.15, animates: !reduceMotion)

                        }

                    }

                    if let message {

                        Text(message)
                            .mokoText(MokoFont.Typeface.body)
                            .foregroundStyle(MokoColor.nightMuted)

                    }

                }
                .position(x: screen.width / 2, y: screen.height / 2 + side / 2 + 56)
                .opacity(showDots ? 1 : 0)

            }
            .frame(width: screen.width, height: screen.height)

        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message ?? "Loading")
        .task { await play() }

    }

    private func play() async {

        guard !reduceMotion else {
            idle = true
            showDots = true
            return
        }

        // Start animations immediately
        idle = true
        
        withAnimation(.easeOut(duration: 0.4)) { showDots = true }

    }

}

private struct PulsingDot: View {
    let delay: Double
    let animates: Bool
    @State private var on = false

    var body: some View {
        Circle()
            .fill(MokoColor.nightMuted)
            .frame(width: 11, height: 11)
            .scaleEffect(on ? 1 : 0.6)
            .opacity(on ? 1 : 0.5)
            .animation(animates ? .easeInOut(duration: 0.6).repeatForever(autoreverses: true).delay(delay) : nil,
                       value: on)
            .onAppear { on = true }
    }
}

// MARK: - Animated mascot

/// The capybara, drawn from vector paths on a 1024 x 1024 grid and animated:
/// body bob, waving arm, blinking eyes, pulsing ground shadow.
struct MokoCapybara: View {

    /// 0 hides the face (snout, mouth, eyes, cheeks) so only the orange body shows.
    var faceOpacity: Double = 1

    /// Turns the waving, bobbing and blinking on or off.
    var isIdle: Bool = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var bobbing = false

    @State private var waving = false

    @State private var eyesClosed = false

    private enum Ink {

        static let line   = Color(hex: 0x3A1A14)

        static let orange = Color(hex: 0xE89B4F)

        static let brown  = Color(hex: 0x8B5A3C)

        static let snout  = Color(hex: 0xA5693F)

        static let cream  = Color(hex: 0xF7DDB0)

        static let pink   = Color(hex: 0xF08E86)

        static let mouth  = Color(hex: 0x4A2323)

        static let tongue = Color(hex: 0xEE8F92)

        static let eye    = Color(hex: 0x3D1F17)

        static let ground = Color(hex: 0x7DA34A)

    }

    var body: some View {

        // Everything is laid out in a 1024-point square, then scaled to fit.
        GeometryReader { geo in

            let side = min(geo.size.width, geo.size.height)

            ZStack {

                // Ground shadow
                SVGPathShape(d: Self.artShadow)

                    .fill(Ink.ground.opacity(0.55))

                    .scaleEffect(bobbing ? 0.92 : 1, anchor: UnitPoint(x: 518 / 1024, y: 872 / 1024))

                // Character (bobs up and down)
                ZStack {

                    solid(Self.artFootL, Ink.brown)

                    solid(Self.artFootR, Ink.brown)

                    solid(Self.artEarL, Ink.orange)

                    solid(Self.artEarR, Ink.orange)

                    flat(Self.artEarInL, Ink.brown)

                    flat(Self.artEarInR, Ink.brown)

                    solid(Self.artTuft, Ink.orange)

                    solid(Self.artBody, Ink.orange)

                    flat(Self.artBelly, Ink.cream)

                    Group {

                    flat(Self.artCheekL, Ink.pink)

                    flat(Self.artCheekR, Ink.pink)

                    flat(Self.artSnout, Ink.snout)

                    line(Self.artNostrilL, 5)

                    line(Self.artNostrilR, 5)

                    line(Self.artNoseLine, 5)

                    solid(Self.artMouth, Ink.mouth)

                    flat(Self.artTongue, Ink.tongue)

                    line(Self.artChin, 4)

                    line(Self.artBrowL, 4)

                    line(Self.artBrowR, 4)

                    // Eyes blink by squashing vertically around their own centre.
                    flat(Self.artEyeL, Ink.eye)

                        .scaleEffect(y: eyesClosed ? 0.08 : 1,

                                     anchor: UnitPoint(x: 397 / 1024, y: 290 / 1024))

                    flat(Self.artEyeR, Ink.eye)

                        .scaleEffect(y: eyesClosed ? 0.08 : 1,

                                     anchor: UnitPoint(x: 637 / 1024, y: 290 / 1024))

                    flat(Self.artHiL, .white).opacity(eyesClosed ? 0 : 1)

                    flat(Self.artHiR, .white).opacity(eyesClosed ? 0 : 1)

                    flat(Self.artSpL, .white).opacity(eyesClosed ? 0 : 1)

                    flat(Self.artSpR, .white).opacity(eyesClosed ? 0 : 1)

                    }

                    .opacity(faceOpacity)

                    // Waving arm pivots at the shoulder.
                    ZStack {

                        solid(Self.artArm, Ink.orange)

                        solid(Self.artHand, Ink.brown)

                    }

                    .rotationEffect(.degrees(waving ? 10 : -14),

                                    anchor: UnitPoint(x: 335 / 1024, y: 540 / 1024))

                }

                .offset(y: bobbing ? -10 : 0)

            }

            .frame(width: 1024, height: 1024)

            .scaleEffect(side / 1024, anchor: .topLeading)

            .frame(width: side, height: side, alignment: .topLeading)

            .frame(maxWidth: .infinity, maxHeight: .infinity)

        }

        .aspectRatio(1, contentMode: .fit)

        .accessibilityHidden(true)

        .onAppear(perform: start)

        .onChange(of: isIdle) { _, _ in start() }

    }

    // MARK: Animation

    private func start() {

        guard isIdle, !reduceMotion, !bobbing else { return }

        withAnimation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true)) {

            bobbing = true

        }

        withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {

            waving = true

        }

    }

    // MARK: Layer helpers

    private func solid(_ d: String, _ fill: Color) -> some View {

        SVGPathShape(d: d)

            .fill(fill)

            .overlay(

                SVGPathShape(d: d)

                    .stroke(Ink.line, style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round))

            )

    }

    private func flat(_ d: String, _ fill: Color) -> some View {

        SVGPathShape(d: d).fill(fill)

    }

    private func line(_ d: String, _ width: CGFloat) -> some View {

        SVGPathShape(d: d)

            .stroke(Ink.line, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))

    }

    // MARK: Artwork (SVG path data on a 1024 grid)

    private static let artShadow = "M 738 872 C 738 887.5 639.5 900 518 900 C 396.5 900 298 887.5 298 872 C 298 856.5 396.5 844 518 844 C 639.5 844 738 856.5 738 872 Z"
    private static let artFootL = "M 447 858 C 447 870.2 423.7 880 395 880 C 366.3 880 343 870.2 343 858 C 343 845.8 366.3 836 395 836 C 423.7 836 447 845.8 447 858 Z"
    private static let artFootR = "M 687 858 C 687 870.2 663.7 880 635 880 C 606.3 880 583 870.2 583 858 C 583 845.8 606.3 836 635 836 C 663.7 836 687 845.8 687 858 Z"
    private static let artEarL = "M 430 200 C 430 221.0 413.0 238 392 238 C 371.0 238 354 221.0 354 200 C 354 179.0 371.0 162 392 162 C 413.0 162 430 179.0 430 200 Z"
    private static let artEarR = "M 681 200 C 681 221.0 664.0 238 643 238 C 622.0 238 605 221.0 605 200 C 605 179.0 622.0 162 643 162 C 664.0 162 681 179.0 681 200 Z"
    private static let artEarInL = "M 410 206 C 410 220.4 401.0 232 390 232 C 379.0 232 370 220.4 370 206 C 370 191.6 379.0 180 390 180 C 401.0 180 410 191.6 410 206 Z"
    private static let artEarInR = "M 665 206 C 665 220.4 656.0 232 645 232 C 634.0 232 625 220.4 625 206 C 625 191.6 634.0 180 645 180 C 656.0 180 665 191.6 665 206 Z"
    private static let artTuft = "M 488 188 Q 494 162 512 150 Q 510 166 518 174 Q 526 160 536 154 Q 540 172 546 188 Z"
    private static let artBody = "M 430 195 C 345 240 312 330 318 405 C 322 470 345 520 322 600 C 306 680 300 760 345 820 Q 385 850 445 840 L 585 840 Q 645 850 690 820 C 722 790 735 740 735 690 C 752 680 778 665 778 635 C 778 580 735 510 690 468 C 705 450 722 420 720 385 C 718 300 665 215 590 195 Q 510 165 430 195 Z"
    private static let artBelly = "M 641 672 C 641 740.5 585.0 796 516 796 C 447.0 796 391 740.5 391 672 C 391 603.5 447.0 548 516 548 C 585.0 548 641 603.5 641 672 Z"
    private static let artCheekL = "M 394 362 C 394 378.6 380.6 392 364 392 C 347.4 392 334 378.6 334 362 C 334 345.4 347.4 332 364 332 C 380.6 332 394 345.4 394 362 Z"
    private static let artCheekR = "M 698 362 C 698 378.6 684.6 392 668 392 C 651.4 392 638 378.6 638 362 C 638 345.4 651.4 332 668 332 C 684.6 332 698 345.4 698 362 Z"
    private static let artSnout = "M 515 280 C 470 280 435 300 432 350 C 430 410 470 450 515 450 C 560 450 600 410 598 350 C 595 300 560 280 515 280 Z"
    private static let artNostrilL = "M 460 322 Q 478 336 496 322"
    private static let artNostrilR = "M 534 322 Q 552 336 570 322"
    private static let artNoseLine = "M 515 345 L 515 412"
    private static let artMouth = "M 452 418 Q 482 434 515 412 Q 548 434 578 418 Q 566 470 515 472 Q 464 470 452 418 Z"
    private static let artTongue = "M 541 454 C 541 461.2 529.4 467 515 467 C 500.6 467 489 461.2 489 454 C 489 446.8 500.6 441 515 441 C 529.4 441 541 446.8 541 454 Z"
    private static let artChin = "M 490 490 Q 515 497 540 490"
    private static let artBrowL = "M 395 242 Q 408 236 420 246"
    private static let artBrowR = "M 612 246 Q 625 236 638 242"
    private static let artEyeL = "M 422 290 C 422 307.1 410.8 321 397 321 C 383.2 321 372 307.1 372 290 C 372 272.9 383.2 259 397 259 C 410.8 259 422 272.9 422 290 Z"
    private static let artEyeR = "M 662 290 C 662 307.1 650.8 321 637 321 C 623.2 321 612 307.1 612 290 C 612 272.9 623.2 259 637 259 C 650.8 259 662 272.9 662 290 Z"
    private static let artHiL = "M 415 280 C 415 285.0 411.0 289 406 289 C 401.0 289 397 285.0 397 280 C 397 275.0 401.0 271 406 271 C 411.0 271 415 275.0 415 280 Z"
    private static let artHiR = "M 637 280 C 637 285.0 633.0 289 628 289 C 623.0 289 619 285.0 619 280 C 619 275.0 623.0 271 628 271 C 633.0 271 637 275.0 637 280 Z"
    private static let artSpL = "M 386 297 L 388.52 303.48 L 395 306 L 388.52 308.52 L 386 315 L 383.48 308.52 L 377 306 L 383.48 303.48 Z"
    private static let artSpR = "M 646 297 L 648.52 303.48 L 655 306 L 648.52 308.52 L 646 315 L 643.48 308.52 L 637 306 L 643.48 303.48 Z"
    private static let artArm = "M 332 598 C 302 548 252 482 227 436 C 207 400 237 372 270 378 C 302 386 332 420 388 484 C 402 502 382 532 352 588 Z"
    private static let artHand = "M 296 410 C 296 428.2 278.1 443 256 443 C 233.9 443 216 428.2 216 410 C 216 391.8 233.9 377 256 377 C 278.1 377 296 391.8 296 410 Z"
}

// MARK: - SVG path parser

/// Draws SVG path data (absolute M, L, C, Q, Z only) scaled from a 1024-point grid.
struct SVGPathShape: Shape {
    let d: String

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 1024
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + CGFloat(x) * scale, y: rect.minY + CGFloat(y) * scale)
        }

        // Put spaces around command letters, then split into tokens.
        var spaced = ""
        for ch in d {
            if ch.isLetter { spaced += " \(ch) " } else { spaced.append(ch) }
        }
        let tokens = spaced.split(whereSeparator: { $0 == " " || $0 == "," }).map(String.init)

        var path = Path()
        var i = 0
        func next() -> Double {
            defer { i += 1 }
            return Double(tokens[i]) ?? 0
        }

        while i < tokens.count {
            let command = tokens[i]
            i += 1
            switch command {
            case "M": path.move(to: point(next(), next()))
            case "L": path.addLine(to: point(next(), next()))
            case "Q":
                let c = point(next(), next())
                let p = point(next(), next())
                path.addQuadCurve(to: p, control: c)
            case "C":
                let c1 = point(next(), next())
                let c2 = point(next(), next())
                let p = point(next(), next())
                path.addCurve(to: p, control1: c1, control2: c2)
            case "Z": path.closeSubpath()
            default: break
            }
        }
        return path
    }
}

#Preview {
    MokoLoadingView()
}

// ==========================================================================
// MARK: - MokoLottie
// ==========================================================================


// MARK: - Animation Catalogue

enum MokoAnimation: String, CaseIterable {
    // Real files in the bundle: the raw value is the exact file name
    case confetti = "confetti"
    case confetti2 = "Confetti 2"
    case empty = "empty"
    case streakFlame = "flame___streak"
    case sparkles = "sparkles"
    case successCheck = "success_check"
    case loading2 = "loading-2"
    case brickBreathing = "[BB] Brick breathing"

    // Placeholders: no raw value of their own
    case mokoWaving, mokoListening, breathing, grounding, guidedImagery, mirrorReflection, strings

    // Exact JSON filename without the .json extension.
    var filename: String { rawValue }

    var defaultLoopMode: Lottie.LottieLoopMode {
        switch self {
        case .streakFlame, .breathing, .loading2, .brickBreathing:
            return .loop
        case .confetti, .confetti2, .sparkles, .successCheck, .empty, .mokoWaving, .mokoListening,
             .grounding, .guidedImagery, .mirrorReflection, .strings:
            return .playOnce
        }
    }

    var respectsReduceMotion: Bool {
        switch self {
        case .confetti, .confetti2, .sparkles:
            return true
        default:
            return false
        }
    }

    var accentColor: Color {
        switch self {
        case .confetti, .confetti2:
            return Color(red: 0.85, green: 0.20, blue: 0.65)
        case .empty:
            return .gray
        case .streakFlame:
            return .yellow
        case .sparkles:
            return .blue
        case .successCheck:
            return .green
        case .mokoWaving, .mokoListening:
            return .orange
        case .breathing, .brickBreathing:
            return Color(hex: 0x365948) // forest green
        case .loading2:
            return MokoColor.nightMuted
        case .grounding:
            return Color(hex: 0x2F4C43) // teal-green
        case .guidedImagery:
            return Color(hex: 0x54457E) // violet
        case .mirrorReflection:
            return Color(hex: 0x55749F) // blue-purple
        case .strings:
            return Color(hex: 0xC4547A) // magenta
        }
    }

    var iconName: String {
        switch self {
        case .confetti, .confetti2: return "party.popper"
        case .empty: return "square.dashed"
        case .streakFlame: return "flame"
        case .sparkles: return "sparkles"
        case .successCheck: return "checkmark.circle"
        case .mokoWaving: return "hand.wave"
        case .mokoListening: return "ear"
        case .breathing, .brickBreathing: return "wind"
        case .loading2: return "arrow.2.circlepath"
        case .grounding: return "leaf"
        case .guidedImagery: return "brain.head.profile"
        case .mirrorReflection: return "person.crop.circle"
        case .strings: return "music.note"
        
        }
    }
}

// MARK: - SwiftUI Lottie View

struct MokoLottieView: View {
    let animation: MokoAnimation

    var loopMode: Lottie.LottieLoopMode? = nil
    var speed: Double = 1.0
    var contentMode: ContentMode = .fit

    @Environment(\.accessibilityReduceMotion)
    private var reduceMotion

    private var effectiveLoopMode: Lottie.LottieLoopMode {
        loopMode ?? animation.defaultLoopMode
    }

    private var resolvedLottieAnimation: LottieAnimation? {
        LottieAnimation.named(animation.filename)
            ?? MokoAnimationAssets.url(named: animation.filename, extension: "json").flatMap { LottieAnimation.filepath($0.path) }
    }

    var body: some View {
        if animation.respectsReduceMotion && reduceMotion {
            fallbackIcon
        } else {
            lottieView
        }
    }

    @ViewBuilder
    private var lottieView: some View {
        if let resolvedLottieAnimation {
            LottieView(animation: resolvedLottieAnimation)
                .configure { view in
                    view.loopMode = effectiveLoopMode
                    view.animationSpeed = CGFloat(speed)
                    view.backgroundBehavior = .pauseAndRestore
                }
                .play()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .aspectRatio(contentMode: contentMode)
                .accessibilityLabel("\(animation.filename) animation")
                .accessibilityHidden(true)
        } else {
            fallbackIcon
        }
    }

    private var fallbackIcon: some View {
        Image(systemName: animation.iconName)
            .font(.system(size: 32))
            .foregroundStyle(animation.accentColor)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

// MARK: - Convenience Modifier

extension View {
    func withLottieAnimation(
        _ animation: MokoAnimation,
        loopMode: Lottie.LottieLoopMode? = nil,
        speed: Double = 1.0,
        alignment: Alignment = .center
    ) -> some View {
        overlay(
            MokoLottieView(
                animation: animation,
                loopMode: loopMode,
                speed: speed
            )
            .allowsHitTesting(false),
            alignment: alignment
        )
    }
}

// MARK: - Preview

#Preview {
    ScrollView {
        VStack(spacing: 20) {
            ForEach(MokoAnimation.allCases, id: \.self) { item in
                VStack(spacing: 8) {
                    Text(item.filename)
                        .font(.caption)

                    MokoLottieView(animation: item)
                        .frame(height: 140)
                        .background(
                            MokoColor.skyTint
                        )
                        .clipShape(
                            RoundedRectangle(cornerRadius: 16)
                        )
                }
            }
        }
        .padding()
    }
    .background(MokoBackdrop())
}

// ==========================================================================
// MARK: - MokoAnimationAssets
// ==========================================================================


/// Central place to locate and load the supplied animation assets.
enum MokoAnimationAssets {
    /// Cached Lottie animation for the inline loader to avoid repeated decoding.
    static let inlineLoaderAnimation: LottieAnimation? = LottieAnimation.named("loading")

    /// Finds a bundled resource URL by trying common animation folders.
    static func url(named name: String, extension ext: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext) { return url }
        let fm = FileManager.default
        guard let bundlePath = Bundle.main.resourcePath else { return nil }
        let candidates = [
            (bundlePath as NSString).appendingPathComponent("\(name).\(ext)"),
            (bundlePath as NSString).appendingPathComponent("Features/Animation/\(name).\(ext)"),
            (bundlePath as NSString).appendingPathComponent("Animation/\(name).\(ext)")
        ]
        for path in candidates where fm.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return nil
    }
}

/// Coordinates animation-related shared state and lifecycle helpers.
@MainActor
final class MokoAnimationManager {
    static let shared = MokoAnimationManager()

    // Preload the inline loader animation once.
    let inlineLoader: LottieAnimation?

    private init() {
        inlineLoader = MokoAnimationAssets.inlineLoaderAnimation
    }
}

// ==========================================================================
// MARK: - CompletionCard
// ==========================================================================


/// Centered completion card with title, message, and action button.
struct CompletionCard: View {
    let title: String
    let message: String
    var button: String = "Continue"
    var onContinue: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            // Mascot celebration mood
            MokoMascot(mood: .cheer, size: 120)

            Text(title)
                .font(.title2.bold())
                .foregroundStyle(MokoColor.night)

            Text(message)
                .font(.body)
                .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                .multilineTextAlignment(.center)

            MokoPrimaryButton(title: button, action: onContinue)
                .padding(.top, 6)
        }
        .padding(24)
        .background(
            MokoColor.surface,
            in: RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
        )
    }
}

/// Modifier to present a completion popup with dimmed background.
/// Scales in and fades out smoothly using MokoMotion.bouncy.
extension View {
    func completionPopup<Popup: View>(
        isPresented: Bool,
        @ViewBuilder content: () -> Popup
    ) -> some View {
        ZStack {
            self

            if isPresented {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .transition(.opacity)

                content()
                    .padding(32)
                    .transition(.scale(scale: 0.8).combined(with: .opacity))
                    // Slide-up variant: .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(MokoMotion.bouncy, value: isPresented)
    }
}

#Preview {
    CompletionCard(
        title: "Quest Complete!",
        message: "Great job staying present today.",
        button: "Next"
    ) { }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.gray.opacity(0.1))
}

// ==========================================================================
// MARK: - MokoCompletionAnimation
// ==========================================================================


/// Expanding ring/ripple animation for completion states across relaxation and onboarding.
struct MokoCompletionAnimation: View {
    let ringDiameter: CGFloat
    @State private var animate = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        ZStack {
            ForEach(0..<2, id: \.self) { i in
                Circle()
                    .stroke(MokoColor.sky.opacity(0.4), lineWidth: 2)
                    .frame(width: ringDiameter, height: ringDiameter)
                    .scaleEffect(animate ? 1.6 : 0.8)
                    .opacity(animate ? 0 : 1)
                    .animation(
                        reduceMotion ? .none : .easeOut(duration: 1.5).repeatForever(autoreverses: false).delay(Double(i) * 0.4),
                        value: animate
                    )
            }
            Circle()
                .fill(MokoColor.sky.opacity(0.2))
                .frame(width: ringDiameter, height: ringDiameter)
        }
        .onAppear {
            animate = true
        }
    }
}

struct MokoCompletionRevealModifier: ViewModifier {
    var isPresented: Bool = true
    
    func body(content: Content) -> some View {
        content
            .overlay(
                Group {
                    if isPresented {
                        // Completion effect placeholder or overlay
                    }
                }
            )
    }
}

extension View {
    func mokoCompletionReveal(isPresented: Bool = true) -> some View {
        self.modifier(MokoCompletionRevealModifier(isPresented: isPresented))
    }
}

// ==========================================================================
// MARK: - CelebrationOverlay
// ==========================================================================


enum CelebrationStyle {
    case confetti
    case balls
}

/// Overlay that displays falling confetti or bouncing balls.
/// Use with .celebration($showEffect) modifier.
struct CelebrationOverlay: View {
    var style: CelebrationStyle = .confetti
    var duration: Double = 3.5

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var start = Date()
    @State private var pieces: [Piece]

    struct Piece {
        let x: Double              // horizontal position (0...1)
        let size: Double
        let speed: Double          // pixels per second
        let spin: Double           // rotation speed
        let delay: Double          // delay before starting
        let decay: Double          // bounce decay rate
        let color: Color
    }

    init(style: CelebrationStyle = .confetti, duration: Double = 3.5) {
        self.style = style
        self.duration = duration

        let count = style == .confetti ? 70 : 14
        let palette: [Color] = [
            MokoColor.nightMuted,
            MokoColor.sky,
            MokoColor.skyTint,
            Color(hex: 0x7C3AED),  // vibrant violet
            Color(hex: 0x10B981),  // mint
        ]

        _pieces = State(initialValue: (0..<count).map { i in
            Piece(
                x: .random(in: 0.05...0.95),
                size: style == .confetti ? .random(in: 6...12) : .random(in: 16...28),
                speed: .random(in: 250...450),
                spin: .random(in: -6...6),
                delay: .random(in: 0...(style == .confetti ? 0.6 : 0.9)),
                decay: .random(in: 0.9...1.4),
                color: palette[i % palette.count]
            )
        })
    }

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation) { timeline in
                Canvas { ctx, size in
                    let t = timeline.date.timeIntervalSince(start)
                    // Fade out during the last 0.5s
                    let fade = max(0, min(1, (duration - t) / 0.5))

                    for p in pieces {
                        let lt = t - p.delay
                        guard lt > 0 else { continue }

                        var c = ctx
                        c.opacity = fade

                        switch style {
                        case .confetti:
                            // Gravity: y = speed*t + 0.5*g*t^2 with sideways sway
                            let g: Double = 300
                            let y = -20 + p.speed * lt + 0.5 * g * lt * lt
                            guard y < size.height + 20 else { continue }

                            c.translateBy(
                                x: p.x * size.width + sin(lt * 3 + p.spin) * 20,
                                y: y
                            )
                            c.rotate(by: .radians(p.spin * lt))
                            c.fill(
                                Path(CGRect(x: 0, y: 0, width: p.size, height: p.size * 0.6)),
                                with: .color(p.color)
                            )

                        case .balls:
                            // Bouncing effect: dampens with each bounce
                            let floorY = size.height - p.size
                            let bounceY = floorY - floorY * exp(-p.decay * lt)
                            let bounceHeight = abs(cos(lt * 3.2))

                            let r = p.size / 2
                            c.fill(
                                Path(ellipseIn: CGRect(
                                    x: p.x * size.width - r,
                                    y: bounceY + bounceHeight * 20 - r,
                                    width: p.size,
                                    height: p.size
                                )),
                                with: .color(p.color)
                            )
                        }
                    }
                }
                .allowsHitTesting(false)
                .ignoresSafeArea()
                .onAppear { start = Date() }
            }
        }
    }
}

/// Modifier to add celebration overlay to any view.
/// Automatically removes itself after duration and fires a success haptic.
extension View {
    func celebration(
        _ isActive: Binding<Bool>,
        style: CelebrationStyle = .confetti,
        duration: Double = 3.5
    ) -> some View {
        overlay {
            if isActive.wrappedValue {
                CelebrationOverlay(style: style, duration: duration)
                    .task {
                        try? await Task.sleep(for: .seconds(duration))
                        isActive.wrappedValue = false
                    }
            }
        }
        .sensoryFeedback(.success, trigger: isActive.wrappedValue) { _, new in new }
    }
}

// ==========================================================================
// MARK: - ScoreReveal
// ==========================================================================


/// Parameter/stat types with their assigned harmonious colors.
enum StatParameter: String, CaseIterable {
    case courage
    case clarity
    case presence
    case warmth

    var title: String {
        self.rawValue.capitalized
    }

    /// Harmonious color palette: violet, green, indigo, teal-green family
    var color: Color {
        switch self {
        case .courage:
            return Color(hex: 0x7C3AED)  // vibrant violet/orchid
        case .clarity:
            return Color(hex: 0x10B981)  // emerald green
        case .presence:
            return Color(hex: 0x4F46E5)  // indigo/periwinkle
        case .warmth:
            return Color(hex: 0x14B8A6)  // teal-green
        }
    }

    /// Lighter version for track/background
    var trackColor: Color {
        color.opacity(0.18)
    }
}

/// Score reveal view showing animated stat bars and average.
struct ScoreReveal: View {
    let scores: [StatParameter: Int]  // 0...100 per stat
    /// How today's average compares with yesterday, in points. Nil hides the row.
    var comparison: Int? = nil
    /// XP earned for this debrief. Zero hides the badge.
    var xp: Int = 0
    /// Current streak, shown beside the XP badge. Zero hides it.
    var streak: Int = 0
    /// When set, a Continue button appears inside the same white card.
    var onContinue: (() -> Void)? = nil
    @State private var fills: [StatParameter: Double] = [:]
    @State private var average = 0
    @State private var tick = 0
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    private var overallAverage: Int? {
        guard scores.count == StatParameter.allCases.count else { return nil }
        return scores.values.reduce(0, +) / StatParameter.allCases.count
    }

    var body: some View {
        VStack(spacing: 22) {
            if let overallAverage {
                // Large average number only when all four skills have valid evidence (Spec §17)
                Text("\(average)")
                    .font(.system(size: 64, weight: .heavy, design: .rounded))
                    .foregroundStyle(MokoColor.night)
                    .contentTransition(.numericText(value: Double(average)))
                    .animation(MokoMotion.snappy, value: average)

                Text("Average Score")
                    .font(.caption)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
            } else if scores.isEmpty {
                Text("Insufficient evidence")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(MokoColor.night)

                Text("No skills had enough evidence to score this time.")
                    .font(.caption)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    .multilineTextAlignment(.center)
            } else {
                Text("\(scores.count) of \(StatParameter.allCases.count) skills assessed")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(MokoColor.night)

                Text("Overall average appears when all four skills are assessed.")
                    .font(.caption)
                    .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                    .multilineTextAlignment(.center)
            }

            Divider()
                .padding(.vertical, 8)

            // A single comparison line keeps the "better than yesterday" story.
            if let comparison {
                HStack(spacing: 4) {
                    Text("Compared to yesterday")
                        .font(.caption)
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.75))

                    Spacer(minLength: 8)

                    Text(comparison >= 0 ? "+\(comparison)" : "\(comparison)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(comparison >= 0 ? MokoColor.sky : MokoColor.error)

                    Text("points")
                        .font(.caption)
                        .foregroundStyle(MokoColor.nightMuted.opacity(0.75))
                }
                .accessibilityElement(children: .combine)
            }

            // Color-coded stat bars
            ForEach(StatParameter.allCases, id: \.self) { stat in
                StatBarRow(
                    stat: stat,
                    value: scores[stat],
                    fill: fills[stat] ?? 0
                )
            }

            // XP and streak sit together so the card still explains the reward.
            if xp > 0 || streak > 0 {
                HStack(spacing: 8) {
                    if xp > 0 {
                        Text("+\(xp) XP")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MokoColor.nightMuted)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(MokoColor.skyTint, in: Capsule())
                    }

                    if streak > 0 {
                        Text("\(streak)-day streak")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(MokoColor.nightMuted)
                            .padding(.horizontal, 10)
                            .frame(height: 26)
                            .background(MokoColor.skyTint, in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity)
            }

            // One button finishes the debrief from inside the same card.
            if let onContinue {
                Button(action: onContinue) {
                    Text("Continue")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(MokoColor.nightMuted, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(.top, 4)
            }
        }
        .padding(24)
        .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 22))
        .sensoryFeedback(.increase, trigger: tick)
        .task {
            if !reduceMotion {
                await reveal()
            } else {
                // In reduce motion mode, skip to final state instantly
                for stat in StatParameter.allCases {
                    if let value = scores[stat] {
                        fills[stat] = Double(value) / 100
                    }
                }
                average = overallAverage ?? 0
            }
        }
    }

    private func reveal() async {
        // Staggered fill animation for each stat bar (250ms delay)
        for stat in StatParameter.allCases {
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.spring(response: 0.7, dampingFraction: 0.8)) {
                fills[stat] = scores[stat].map { Double($0) / 100 } ?? 0
            }
            tick += 1
        }

        // Count up the average in 20 steps only when all 4 skills are assessed
        guard let target = overallAverage else { return }
        for step in 1...20 {
            try? await Task.sleep(for: .milliseconds(30))
            average = target * step / 20
        }
    }
}

/// Individual colored stat bar row with title, capsule fill, and numeric value.
struct StatBarRow: View {
    let stat: StatParameter
    let value: Int?
    let fill: Double

    var body: some View {
        HStack(spacing: 12) {
            Text(stat.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(MokoColor.night)
                .frame(width: 84, alignment: .leading)

            GeometryReader { g in
                ZStack(alignment: .leading) {
                    // Track (light background)
                    Capsule()
                        .fill(stat.trackColor)

                    // Fill (vibrant color)
                    Capsule()
                        .fill(stat.color)
                        .frame(width: g.size.width * fill)
                }
            }
            .frame(height: 12)

            Text(value.map(String.init) ?? "No evidence")
                .font(value == nil ? .caption : .system(.subheadline, design: .rounded).weight(.semibold))
                .contentTransition(.numericText())
                .animation(MokoMotion.snappy, value: fill)
                .frame(width: 76, alignment: .trailing)
                .foregroundStyle(value == nil ? MokoColor.nightMuted.opacity(0.75) : stat.color)
                .accessibilityLabel(value == nil ? "No evidence for \(stat.title)" : "\(stat.title) \(value ?? 0)")
        }
    }
}

#Preview {
    ScoreReveal(scores: [
        .courage: 78,
        .clarity: 85,
        .presence: 72,
        .warmth: 88
    ])
        .padding()
        .frame(maxHeight: .infinity, alignment: .top)
        .background(MokoColor.surface)
}

// ==========================================================================
// MARK: - RevealModifier
// ==========================================================================


/// Entrance animation modifier: fades in, rises up, and scales from 0.96 → 1.0.
/// Applied with staggered delays per index for sequential reveals.
struct RevealModifier: ViewModifier {
    let index: Int
    @State private var isVisible = false
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 24)
            .scaleEffect(isVisible ? 1 : 0.96)
            .onAppear {
                if !reduceMotion {
                    withAnimation(MokoMotion.snappy.delay(Double(index) * 0.08)) {
                        isVisible = true
                    }
                } else {
                    isVisible = true
                }
            }
    }
}

/// Cards ease in as they scroll onto the screen and ease out as they leave,
/// so scrolling feels soft instead of flat. Off when Reduce Motion is on.
struct MokoScrollEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        // .scrollTransition reads where the card sits in the scroll view and
        // blends from "at the edge" (phase not identity) to "fully on screen".
        let reduceMotion = reduceMotion
        return content.scrollTransition(.interactive, axis: .vertical) { view, phase in
            let still = reduceMotion || phase.isIdentity
            return view
                .scaleEffect(still ? 1 : 0.92)
                .opacity(still ? 1 : 0.4)
                .offset(y: still ? 0 : phase.value * 14)
        }
    }
}

extension View {
    /// Soft scale-and-fade as the view scrolls in and out. Use on cards in a ScrollView.
    func mokoScrollEffect() -> some View {
        modifier(MokoScrollEffect())
    }

    /// Apply staggered entrance reveal to a view.
    /// - Parameter index: Order in the sequence (0, 1, 2, ...). Each adds 0.08s delay.
    func mokoReveal(index: Int = 0) -> some View {
        modifier(RevealModifier(index: index))
    }
}

// ==========================================================================
// MARK: - MokoTickCompleteView
// ==========================================================================


/// Plays the success-check animation for completion moments.
/// Uses the bundled Lottie asset, so there is no WebKit or SVG engine involved.
struct MokoTickCompleteView: View {
    // How big the animation should appear on screen.
    var size: CGFloat = 240

    var body: some View {
        MokoLottieView(animation: .successCheck)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// ==========================================================================
// MARK: - Moko Playful redesign components (2026-12)
// ==========================================================================

// MARK: - The hand-drawn wave edge

/// A smooth wave that trims the bottom of a Sky or Sunshine top band.
/// The bottom edge of the shape is the wave; the top is flat.
struct MokoWave: Shape {
    /// How high the wave peaks above the flat bottom of the band.
    var amplitude: CGFloat = 16
    /// How far one full wave stretches.
    var wavelength: CGFloat = 180

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let height = rect.height

        // The wave goes up and down like a little hand-drawn mark.
        func topY(at x: CGFloat) -> CGFloat {
            height / 2 - amplitude * sin((x / wavelength) * .pi * 2)
        }

        path.move(to: CGPoint(x: rect.minX, y: topY(at: rect.minX)))
        var x = rect.minX
        var y = topY(at: x)
        let step = wavelength / 8
        while x < rect.maxX {
            let nextX = min(x + step, rect.maxX)
            let nextY = topY(at: nextX)
            let dx = nextX - x
            let dy = nextY - y
            let length = max(0.01, (dx * dx + dy * dy).squareRoot())
            let nx = -dy / length * amplitude * 0.5
            let ny = dx / length * amplitude * 0.5
            path.addCurve(
                to: CGPoint(x: nextX, y: nextY),
                control1: CGPoint(x: x + nx, y: y + ny),
                control2: CGPoint(x: nextX - nx, y: nextY - ny)
            )
            x = nextX
            y = nextY
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// A Sky or Sunshine top band whose bottom edge is a hand-drawn wave.
/// Welcome, reinforcement, loader and celebration screens use this.
struct MokoWaveBand: View {
    /// The colour of the band: Sky or Sunshine from the playful palette.
    var color: Color = MokoColor.sky
    /// How tall the band is before the wave trims it.
    var height: CGFloat = 650

    var body: some View {
        ZStack {
            MokoWave(amplitude: 30, wavelength: 200)
                .fill(color)
                // Flip the filled shape so the colour sits above the wavy edge.
                .scaleEffect(y: -1)
                .frame(height: height)
        }
    }
}

#Preview{
    MokoWaveBand()
}
// MARK: - The one primary button

/// The darker lower edge follows the pill instead of becoming a straight line.
struct MokoPrimaryButtonBackground: View {
    let fill: Color

    var body: some View {
        ZStack(alignment: .bottom) {
           

            Capsule()
                .fill(fill)
                .padding(.bottom, 3)
        }
        .accessibilityHidden(true)
    }
}

/// The single primary action, with a Tangerine pill and a Night label.
struct MokoPrimaryButton: View {
    /// The button text, in sentence case.
    var title: String
    /// Off when the screen has nothing to do yet.
    var isEnabled: Bool = true
    /// What happens on tap.
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(MokoFont.bodyBold)
                .foregroundStyle(MokoColor.night)
                .frame(maxWidth: .infinity)
                .frame(height: MokoLayout.primaryButtonHeight)
                .background {
                    MokoPrimaryButtonBackground(
                        fill: isEnabled ? MokoColor.tangerine : MokoColor.tangerine.opacity(0.35)
                    )
                }
        }
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(title)
    }
}

// MARK: - Thin progress bar

/// The onboarding progress bar: Tangerine fill on a soft Sky track.
struct MokoProgressBar: View {
    /// How far the journey has gone, from 0 to 1.
    var progress: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(MokoColor.skyTint)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(MokoColor.tangerine)
                    .frame(width: geo.size.width * min(max(progress, 0), 1))
            }
            .frame(height: MokoLayout.progressBarHeight)
        }
        .frame(height: MokoLayout.progressBarHeight)
    }
}

// MARK: - Flat cards

extension View {
    /// Flat card for the redesign: white fill, 24pt radius, no shadow, no gradient.
    func mokoFlatCard() -> some View {
        background {
            RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
                .fill(MokoColor.surface)
        }
        .contentShape(
            RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
        )
    }

    /// Flat card that reads as selected: Sunshine fill, 3pt Night outline and a check.
    /// Not selected: plain white flat card.
    func mokoSelectedCard(selected: Bool) -> some View {
        modifier(MokoSelectedCardModifier(selected: selected))
    }
}

private struct MokoSelectedCardModifier: ViewModifier {
    var selected: Bool

    func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
                    .fill(selected ? MokoColor.sunshine : MokoColor.surface)
            }
            .overlay(alignment: .trailing) {
                Image(systemName: "checkmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(MokoColor.night)
                    .opacity(selected ? 1 : 0)
                    .frame(width: 30, height: 30)
                    .padding(.trailing, 14)
            }
            .overlay {
                RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
                    .strokeBorder(
                        MokoColor.night.opacity(selected ? 1 : 0),
                        lineWidth: selected ? MokoLayout.selectedOutline : 0
                    )
            }
            .contentShape(
                RoundedRectangle(cornerRadius: MokoLayout.cardRadius, style: .continuous)
            )
    }
}
