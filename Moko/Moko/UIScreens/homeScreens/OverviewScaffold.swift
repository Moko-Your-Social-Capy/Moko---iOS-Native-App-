//
//  OverviewScaffold.swift
//  Moko
//
//  Redesigned Overview — warm card layout inspired by the reference design.
//  Header: greeting + avatar. Hero mascot card. Mission card. Growth cards (Insights, Calm Down).
//
//  Navigation:
//  - Avatar button  → ProfileOverView sheet
//  - Insights card  → RadarInfoSheet → InsightsView
//  - Calm Down card → SummaryView
//

import SwiftUI
import SwiftData

private typealias Theme = MokoScreenTheme

// MARK: - Palette (local to this screen)

private enum OVColor {
    /// Warm cream page background.
    static let pageBg      = Color(hex: 0xFFF3E6)
    /// Vibrant peach-orange — Mission card.
    static let missionCard = Color(hex: 0xFFCBA4)
    /// Vibrant lavender-purple — Insights card.
    static let insightCard = Color(hex: 0xD4C4F9)
    /// Vibrant mint-green — Calm Down card.
    static let calmCard    = Color(hex: 0xB6EDCE)
    /// Hero mascot card background.
    static let heroCard    = Color(hex: 0xE2D4FF)
    /// Primary text.
    static let ink         = Color(hex: 0x2C2018)
    /// Muted text.
    static let muted       = Color(hex: 0x7A6558)
    /// Accent purple for headings.
    static let accent      = Color(hex: 0x5B35B0)
    /// Warm orange for CTA.
    static let cta         = Color(hex: 0xD05E10)
    /// Green for positive delta.
    static let green       = Color(hex: 0x1A7A42)
    /// Red-brown for negative delta.
    static let red         = Color(hex: 0xB03020)
}

// MARK: - Scaffold

struct OverviewScaffold<MissionCard: View>: View {
    private let missionCard: MissionCard

    init(@ViewBuilder missionCard: () -> MissionCard) {
        self.missionCard = missionCard()
    }

    @Query private var profiles:  [Profile]
    @Query private var insights:  [InsightsModel]
    @Query private var calmDowns: [CalmDownModel]
    // Every saved activity. The streak is counted from these real records.
    @Query private var activities: [ActivityRecord]

    @State private var showRadarInfo = false
    @State private var openInsights  = false
    @State private var showInsights  = false
    @State private var showProfile   = false

    @Environment(\.endSession) private var endSession

    private var data: OverviewData { OverviewData(insights: insights, calmDowns: calmDowns) }

    // Live streak count: 0 until the first quest, then grows each active day.
    private var streak: Int {
        StreakService.shared.stats(from: activities).currentStreak
    }

    private var firstName: String {
        let full = profiles.first?.username.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return full.components(separatedBy: " ").first ?? full
    }

    var body: some View {
        NavigationStack {
            ZStack {
                OVColor.pageBg.ignoresSafeArea()

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 16) {
                        headerSection
                        mascotHeroCard
                        missionSection
                        growthRow
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .padding(.bottom, Theme.Space.tabBand)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showInsights) { InsightsView() }
            .sheet(isPresented: $showRadarInfo, onDismiss: {
                if openInsights { openInsights = false; showInsights = true }
            }) {
                RadarInfoSheet(onViewInsights: { openInsights = true })
            }
            .sheet(isPresented: $showProfile) {
                ProfileOverView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.hidden)
                    .environment(\.endSession) { reason in
                        showProfile = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            endSession?(reason)
                        }
                    }
            }
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 12) {
            // Avatar circle
            Button { showProfile = true } label: {
                ZStack {
                    Circle().fill(OVColor.insightCard)
                    avatarGlyph
                }
                .frame(width: 46, height: 46)
                .overlay(Circle().strokeBorder(OVColor.accent.opacity(0.25), lineWidth: 1.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open profile")

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(firstName.isEmpty ? "Hey there" : "Hey, \(firstName)")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .foregroundStyle(OVColor.ink)
                    Text("👋")
                        .font(.system(size: 16))
                }
                Text("Here's your overview")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(OVColor.muted)
            }

            Spacer(minLength: 0)

            streakBadge
        }
        .padding(.top, 6)
    }

    // MARK: - Streak badge

    /// Flame plus the number of active days. Gray at 0, warm orange once a day counts.
    private var streakBadge: some View {
        HStack(spacing: 5) {
            // SF Symbol "flame.fill" is a vector icon, so it stays sharp at every size.
            Image(systemName: "flame.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(streak > 0 ? OVColor.cta : OVColor.muted.opacity(0.55))
                // A small bounce when the number changes celebrates the new day.
                .symbolEffect(.bounce, value: streak)

            Text("\(streak)")
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(streak > 0 ? OVColor.ink : OVColor.muted)
                // Slides the digits when the streak goes from 0 to 1, 1 to 2, and so on.
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(
            Capsule().fill(streak > 0 ? OVColor.cta.opacity(0.12) : OVColor.ink.opacity(0.05))
        )
        // A light edge keeps the badge readable on the cream page.
        .overlay(
            Capsule().strokeBorder(
                streak > 0 ? OVColor.cta.opacity(0.25) : OVColor.ink.opacity(0.08),
                lineWidth: 1
            )
        )
        .animation(Theme.Motion.tap, value: streak)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(streak == 0 ? "No streak yet" : "\(streak) day streak")
    }

    @ViewBuilder
    private var avatarGlyph: some View {
        if let name = profiles.first?.username, !name.isEmpty {
            Text(String(name.prefix(2)).uppercased())
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(OVColor.accent)
        } else {
            Image(systemName: "person.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(OVColor.accent)
        }
    }

    // MARK: - Mascot hero card

    private var mascotHeroCard: some View {
        ZStack(alignment: .bottomTrailing) {
            // Decorative circles
            Circle()
                .fill(OVColor.accent.opacity(0.07))
                .frame(width: 140, height: 140)
                .offset(x: 40, y: -20)

            Circle()
                .fill(OVColor.cta.opacity(0.07))
                .frame(width: 90, height: 90)
                .offset(x: 20, y: 30)

            // Text side
            VStack(alignment: .leading, spacing: 6) {
                Text("Your Daily\nMission Awaits")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundStyle(OVColor.accent)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)

                Text("Slide below to begin!")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(OVColor.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 20)
            .padding(.vertical, 24)
            .padding(.trailing, 130)

            // Mascot image
            Image("MokoMascot")
                .resizable()
                .scaledToFit()
                .frame(width: 120, height: 120)
                .padding(.trailing, 12)
                .padding(.bottom, 0)
        }
        .frame(maxWidth: .infinity)
        // Rounded clip keeps the decorative circles and mascot inside the card's corners.
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overviewCardSurface(fill: OVColor.heroCard, glow: OVColor.accent, cornerRadius: 24)
    }

    // MARK: - Mission

    private var missionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Today's Mission")

            ZStack(alignment: .topTrailing) {
                // Soft circle decoration
                Circle()
                    .fill(OVColor.cta.opacity(0.10))
                    .frame(width: 100, height: 100)
                    .offset(x: 20, y: -20)

                missionCard
                    .padding(.horizontal, 18)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            // The clip stops the circle decoration from spilling past the rounded corners.
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overviewCardSurface(fill: OVColor.missionCard, glow: OVColor.cta, cornerRadius: 20)
        }
    }

    // MARK: - Growth row (side by side)

    private var growthRow: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionLabel("Growth")

            HStack(alignment: .top, spacing: 12) {
                insightsCard
                calmDownCard
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Insights card

    private var insightsCard: some View {
        Button { showRadarInfo = true } label: {
            growthCard(color: OVColor.insightCard, accentColor: OVColor.accent) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Insights")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(OVColor.accent)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(OVColor.accent.opacity(0.5))
                    }

                    insightsDeltaView
                        .padding(.top, 8)

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(Int(data.insights.overall.rounded()))")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(OVColor.accent)
                        Text("overall")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(OVColor.muted)
                    }
                    .padding(.top, 8)

                    Spacer(minLength: 8)

                    MokoRadarChart(scores: data.insights)
                        .frame(width: 80, height: 80)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var insightsDeltaView: some View {
        let sorted = insights.sorted { $0.date < $1.date }
        if sorted.count < 2 {
            Text("Try a quest")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(OVColor.muted)
        } else {
            let prev    = InsightsScores(records: [sorted[sorted.count - 2]])
            let current = InsightsScores(records: [sorted[sorted.count - 1]])
            if prev.overall > 0 {
                let diff  = current.overall - prev.overall
                let isUp  = diff >= 0
                HStack(spacing: 3) {
                    Image(systemName: isUp ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 11, weight: .bold))
                    Text("\(abs(Int(diff.rounded())))")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                }
                .foregroundStyle(isUp ? OVColor.green : OVColor.red)
            } else {
                Text("Try a quest")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(OVColor.muted)
            }
        }
    }

    // MARK: - Calm Down card

    private var calmDownCard: some View {
        NavigationLink { SummaryView() } label: {
            growthCard(color: OVColor.calmCard, accentColor: OVColor.green) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Calm Down")
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(OVColor.green)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(OVColor.green.opacity(0.5))
                    }

                    lastExerciseLabel
                        .padding(.top, 8)

                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text("\(data.calmDownMinutes)")
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(OVColor.green)
                        Text("min")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(OVColor.muted)
                    }
                    .padding(.top, 8)

                    Spacer(minLength: 8)

                    MokoBarChart(values: data.calmDownBars)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var lastExerciseLabel: some View {
        let title = calmDowns.max(by: { $0.date < $1.date })?.exerciseTitle
        Text(title ?? "Try Relax")
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(title != nil ? OVColor.green : OVColor.muted)
            .lineLimit(1)
    }

    // MARK: - Shared helpers

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 18, weight: .bold, design: .rounded))
            .foregroundStyle(OVColor.ink)
    }

    private func growthCard<Content: View>(
        color: Color,
        accentColor: Color,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .overviewCardSurface(fill: color, glow: accentColor, cornerRadius: 20)
    }
}

// MARK: - Card surface

/// Gives every Overview card the same pale fill, a hairline tinted edge and a soft lift.
private struct OverviewCardSurface: ViewModifier {
    /// Colour behind the card content.
    let fill: Color
    /// Card accent used to tint the edge and shadow.
    let glow: Color
    /// Rounded corner size, matching the card's shape.
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            // A 1 pt tinted line keeps pale cards from blending into the cream page.
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(glow.opacity(0.16), lineWidth: 1)
            )
            // A soft, wide shadow lifts the card a little off the page.
            .shadow(color: glow.opacity(0.12), radius: 10, x: 0, y: 5)
    }
}

private extension View {
    /// One call applies the shared Overview card edge and shadow.
    func overviewCardSurface(fill: Color, glow: Color, cornerRadius: CGFloat) -> some View {
        modifier(OverviewCardSurface(fill: fill, glow: glow, cornerRadius: cornerRadius))
    }
}

#Preview {
    OverviewScaffold {
        Text("Mission card here")
            .font(.headline)
    }
    .modelContainer(
        for: [Profile.self, Quest.self, InsightsModel.self, CalmDownModel.self, ActivityRecord.self],
        inMemory: true
    )
}
