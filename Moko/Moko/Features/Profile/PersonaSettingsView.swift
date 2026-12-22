//
//  PersonaSettingsView.swift
//  Moko
//
//  Lets the user change the answers from onboarding: college, job or business,
//  and single or not. Quests and the debrief read them from UserDefaults.
//

import SwiftUI

struct PersonaSettingsView: View {
    // Saved answers, shared with onboarding and the quest prompts.
    @AppStorage(UserPersona.lifeStageKey) private var lifeStageRaw = ""
    @AppStorage(UserPersona.relationshipKey) private var relationshipRaw = ""

    var body: some View {
        List {
            Section("What fills your days?") {
                Picker("You are", selection: $lifeStageRaw) {
                    Text("Not set").tag("")
                    ForEach(LifeStage.allCases) { stage in
                        Text(stage.title).tag(stage.rawValue)
                    }
                }
                .tint(MokoColor.tangerine)
            }
            .listRowBackground(MokoColor.surface)

            Section("Relationship") {
                Picker("You are", selection: $relationshipRaw) {
                    Text("Not set").tag("")
                    ForEach(RelationshipStatus.allCases) { status in
                        Text(status.title).tag(status.rawValue)
                    }
                }
                .tint(MokoColor.tangerine)
            }
            .listRowBackground(MokoColor.surface)

            Section {
                Text("Moko uses this to pick quests that fit your real life, and to choose people and words in the debrief.")
                    .mokoText(MokoFont.Typeface.caption)
                    .foregroundStyle(MokoColor.nightMuted)
            }
            .listRowBackground(MokoColor.surface)
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Your life")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(MokoColor.skyTint, for: .navigationBar)
    }
}

#Preview {
    NavigationStack { PersonaSettingsView() }
}
