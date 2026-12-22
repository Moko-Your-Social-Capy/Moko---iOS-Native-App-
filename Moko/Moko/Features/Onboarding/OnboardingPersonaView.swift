//
//  OnboardingPersonaView.swift
//  Moko
//
//  The onboarding step that asks what the user does (college, job, business)
//  and whether they are single. Quests and the debrief use the answers to fit
//  the user's real life and to pick a fitting tone.
//

import SwiftUI

/// Two short questions, each with big tappable cards.
struct OnboardingPersonaView: View {
    var initialLifeStage: LifeStage?
    var initialRelationship: RelationshipStatus?
    var onContinue: (LifeStage, RelationshipStatus) -> Void

    // The picked answers; Continue stays off until both are picked.
    @State private var lifeStage: LifeStage?
    @State private var relationship: RelationshipStatus?
    // A light tap confirms each pick.
    @State private var tapTick = 0

    init(initialLifeStage: LifeStage? = nil,
         initialRelationship: RelationshipStatus? = nil,
         onContinue: @escaping (LifeStage, RelationshipStatus) -> Void) {
        self.initialLifeStage = initialLifeStage
        self.initialRelationship = initialRelationship
        self.onContinue = onContinue
        _lifeStage = State(initialValue: initialLifeStage)
        _relationship = State(initialValue: initialRelationship)
    }

    private var canContinue: Bool {
        lifeStage != nil && relationship != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // The same bubble the name and age steps use.
                OnboardingMascotPrompt(message: "What fills your days right now?")
                    .padding(.top, 24)

                group(title: "You are…") {
                    ForEach(LifeStage.allCases) { stage in
                        optionRow(
                            title: stage.title,
                            detail: stage.detail,
                            symbol: stage.symbol,
                            isSelected: lifeStage == stage
                        ) {
                            lifeStage = stage
                            tapTick += 1
                        }
                    }
                }

                group(title: "And you are…") {
                    ForEach(RelationshipStatus.allCases) { status in
                        optionRow(
                            title: status.title,
                            detail: status.detail,
                            symbol: status.symbol,
                            isSelected: relationship == status
                        ) {
                            relationship = status
                            tapTick += 1
                        }
                    }
                }

                Text("This helps Moko pick quests and words that fit your real life. You can change it later.")
                    .font(MokoFont.bodyMD)
                    .foregroundStyle(MokoColor.nightMuted)
                    .multilineTextAlignment(.leading)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
        .scrollIndicators(.hidden)
        .background(MokoColor.skyTint.ignoresSafeArea())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            MokoPrimaryButton(title: "Continue", isEnabled: canContinue) {
                guard let lifeStage, let relationship else { return }
                onContinue(lifeStage, relationship)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            .background(MokoColor.skyTint)
        }
        .sensoryFeedback(.selection, trigger: tapTick)
    }

    // A small heading above one group of cards.
    private func group<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(MokoFont.headlineMD)
                .foregroundStyle(MokoColor.night)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // One tappable card; the picked card gets a yellow border and a check mark.
    private func optionRow(title: String, detail: String, symbol: String, isSelected: Bool, tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(MokoColor.night)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(isSelected ? MokoColor.sunshine : MokoColor.skyTint))

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(MokoFont.bodyBold)
                        .foregroundStyle(MokoColor.night)
                    Text(detail)
                        .font(MokoFont.bodyMD)
                        .foregroundStyle(MokoColor.nightMuted)
                        .multilineTextAlignment(.leading)
                }

                Spacer(minLength: 8)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isSelected ? MokoColor.night : MokoColor.nightMuted.opacity(0.4))
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MokoColor.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(isSelected ? MokoColor.sunshine : MokoColor.night.opacity(0.08), lineWidth: isSelected ? 2.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    OnboardingPersonaView { _, _ in }
}
