//
//  UserSettingsView.swift
//  Mammioux
//
//  Created by Teresa Van Dusen on 8/29/20.
//

import SwiftUI

struct UserSettingsView: View {
    @Environment(UserSettings.self) private var settings
    @Environment(\.managedObjectContext) private var viewContext

    @FetchRequest(sortDescriptors: []) private var events: FetchedResults<NursingEvent>
    @State private var isConfirmingDeleteAll = false

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section("Baby") {
                TextField("Baby's name", text: $settings.babyName)
                    .textInputAutocapitalization(.words)
                    .submitLabel(.done)
            }

            Section {
                Stepper(value: $settings.leftSideMinutes, in: UserSettings.minutesRange) {
                    LabeledContent("Left side", value: minutesText(settings.leftSideMinutes))
                }
                Stepper(value: $settings.rightSideMinutes, in: UserSettings.minutesRange) {
                    LabeledContent("Right side", value: minutesText(settings.rightSideMinutes))
                }
            } header: {
                Text("Breastfeeding Goal per Side")
            } footer: {
                Text("WHO recommends breastfeeding on demand, at least 8 times in 24 hours, and letting your baby finish the first breast before offering the second. A goal of at least 10 minutes per side is a common starting point; follow your baby's cues.")
            }

            Section {
                Picker("Units", selection: $settings.bottleUnit) {
                    ForEach(VolumeUnit.allCases) { unit in
                        Text(unit.localizedName).tag(unit)
                    }
                }
                .pickerStyle(.segmented)

                Stepper(value: $settings.bottleSize, in: settings.bottleUnit.range, step: settings.bottleUnit.step) {
                    LabeledContent("Bottle size", value: settings.bottleUnit.format(settings.bottleSize))
                }
            } header: {
                Text("Bottle")
            } footer: {
                Text("About 60 ml (2 oz) per feed is typical in a newborn's first week, increasing as your baby grows. Follow your pediatrician's advice.")
            }

            Section {
                Toggle("Voice commands", isOn: $settings.voiceCommandsEnabled)
                Toggle("Announce starting side", isOn: $settings.announcesSide)
            } header: {
                Text("Voice")
            } footer: {
                Text("While the app is open, say \"Start\" (or \"Start left\", \"Start right\"), \"Change side\", \"Stop\", \"Quiet\" to silence the song, \"Play\" to resume it, or \"Bottle\" to start a bottle feed. When you stop a bottle by voice, say how much your baby drank, such as \"60\" or \"2 ounces\", or \"All of it\".")
            }

            Section {
                Button("Restore Recommended Settings") {
                    settings.restoreRecommendedDefaults()
                }
            }

            // Kept at the bottom of Settings, away from everyday controls, so it isn't tapped by accident.
            Section {
                Button("Delete All Feeding Records", role: .destructive) {
                    isConfirmingDeleteAll = true
                }
                .disabled(events.isEmpty)
            } header: {
                Text("Feeding Log")
            } footer: {
                Text("Permanently removes every feeding from this device. Use the share button on the log first if you want to keep a copy.")
            }
        }
        .confirmationDialog(
            "Delete all feeding records?",
            isPresented: $isConfirmingDeleteAll,
            titleVisibility: .visible
        ) {
            Button("Delete All", role: .destructive, action: deleteAllRecords)
        } message: {
            Text("Every feeding in the log will be removed. This can't be undone.")
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
    }

    private func deleteAllRecords() {
        events.forEach(viewContext.delete)
        do {
            try viewContext.save()
        } catch {
            viewContext.rollback()
        }
    }

    private func minutesText(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.minutes], width: .abbreviated))
    }
}

#Preview {
    NavigationStack {
        UserSettingsView()
    }
    .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
    .environment(UserSettings.shared)
}
