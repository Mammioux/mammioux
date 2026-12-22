//
//  ContentView.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/11/20.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(UserSettings.self) private var settings
    @State private var session = NursingSession()

    @State private var isAskingBottleAmount = false
    @State private var bottleAmountDrunk: Double = 0

    var body: some View {
        VStack(spacing: 0) {
            if !settings.babyName.isEmpty {
                Text(settings.babyName)
                    .font(.title2.bold())
                    .padding(.top, 8)
            }

            HStack(spacing: 8) {
                SourceButton(
                    feedingMethod: .leftBreast,
                    isActive: session.activeMethod == .leftBreast,
                    stopWatch: session.stopWatchLS,
                    goalMinutes: settings.leftSideMinutes
                ) { toggle(.leftBreast) }

                SourceButton(
                    feedingMethod: .bottle,
                    isActive: session.activeMethod == .bottle,
                    stopWatch: session.stopWatchB,
                    bottleText: settings.bottleUnit.format(settings.bottleSize)
                ) { toggle(.bottle) }

                SourceButton(
                    feedingMethod: .rightBreast,
                    isActive: session.activeMethod == .rightBreast,
                    stopWatch: session.stopWatchRS,
                    goalMinutes: settings.rightSideMinutes
                ) { toggle(.rightBreast) }
            }
            .padding(.horizontal)

            NursingLogView()
        }
        .alert(bottleQuestion, isPresented: $isAskingBottleAmount) {
            TextField("Amount", value: $bottleAmountDrunk, format: .number)
                .keyboardType(.decimalPad)
            Button("Save") {
                session.stop(.bottle, amountML: settings.bottleUnit.toMilliliters(bottleAmountDrunk), in: viewContext)
            }
            Button("Keep Feeding", role: .cancel) {}
        } message: {
            Text("Enter the amount in \(settings.bottleUnit.localizedName.lowercased()).")
        }
    }

    private var bottleQuestion: String {
        settings.babyName.isEmpty
            ? String(localized: "How much did your baby drink?")
            : String(localized: "How much did \(settings.babyName) drink?")
    }

    private func toggle(_ method: FeedingMethod) {
        if session.activeMethod == method {
            if method == .bottle {
                // Ask how much was actually drunk, starting from the bottle size.
                bottleAmountDrunk = settings.bottleSize
                isAskingBottleAmount = true
            } else {
                session.stop(method, in: viewContext)
            }
        } else {
            session.start(method, bottleSizeML: settings.bottleSizeInMilliliters, in: viewContext)
        }
    }
}

#Preview {
    ContentView()
        .environment(\.managedObjectContext, PersistenceController.preview.container.viewContext)
        .environment(UserSettings.shared)
}
