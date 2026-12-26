//
//  ContentView.swift
//  Mammioux
//
//  Created by Teresa Van Dusen on 8/11/20.
//

import SwiftUI

struct ContentView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(UserSettings.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @State private var session = NursingSession()
    @State private var voiceCommands = VoiceCommandListener()
    /// True once the app has handled coming to the foreground; reset when it goes to the background.
    @State private var isOpen = false

    @State private var isAskingBottleAmount = false
    @State private var bottleAmountDrunk: Double = 0
    /// True while the bottle question was asked aloud and a spoken answer is expected.
    @State private var isAwaitingSpokenAmount = false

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
                saveBottle(amountML: settings.bottleUnit.toMilliliters(bottleAmountDrunk))
            }
            Button("Keep Feeding", role: .cancel) {}
        } message: {
            Text("Enter the amount in \(settings.bottleUnit.localizedName.lowercased()).")
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active where !isOpen:
                isOpen = true
                appOpened()
            case .background:
                isOpen = false
                voiceCommands.stop()
            default:
                break
            }
        }
        .onChange(of: isAskingBottleAmount) { _, isAsking in
            if !isAsking { isAwaitingSpokenAmount = false }
        }
        .onChange(of: settings.voiceCommandsEnabled) { _, isEnabled in
            if isEnabled {
                startListening()
            } else {
                voiceCommands.stop()
            }
        }
    }

    // MARK: - Voice

    /// Announces the side to start on and starts listening for voice commands.
    private func appOpened() {
        if settings.voiceCommandsEnabled {
            // Set up the shared audio session before speaking so the announcement isn't cut off.
            VoiceCommandListener.configureAudioSession()
        }
        if settings.announcesSide, session.activeMethod == nil {
            let side = NursingSession.suggestedSide(in: viewContext)
            SpeechAnnouncer.shared.announce(side == .rightBreast
                ? String(localized: "Start feeding on the right side.")
                : String(localized: "Start feeding on the left side."))
        }
        startListening()
    }

    private func startListening() {
        guard settings.voiceCommandsEnabled else { return }
        Task { await voiceCommands.start { heard($0) } }
    }

    /// Routes a phrase to the bottle question if it's waiting for a spoken answer, otherwise to commands.
    private func heard(_ transcript: String) {
        if isAwaitingSpokenAmount, isAskingBottleAmount {
            // Anything that isn't an answer (including the question echoed back) is ignored.
            if let reply = BottleAmountReply.parse(transcript) {
                answerBottleQuestion(reply)
            }
            return
        }
        VoiceCommand.commands(in: transcript).forEach(handle)
    }

    private func handle(_ command: VoiceCommand) {
        switch command {
        case .start(let side):
            if let side {
                if session.activeMethod != side { toggle(side) }
            } else if session.activeMethod == nil {
                toggle(NursingSession.suggestedSide(in: viewContext))
            }
        case .changeSide:
            if let other = session.activeMethod?.oppositeSide {
                toggle(other)
            }
        case .stop:
            if let active = session.activeMethod {
                toggle(active)
                if active == .bottle { askBottleAmountByVoice() }
            }
        case .quiet:
            session.muteMusic()
        case .play:
            session.playMusic()
        case .bottle:
            if session.activeMethod != .bottle {
                toggle(.bottle)
            }
        }
    }

    /// Asks the bottle question aloud and listens for the answer while the alert is open.
    private func askBottleAmountByVoice() {
        isAwaitingSpokenAmount = true
        // Keep the question free of answer words ("all", "cancel") so its echo isn't taken as a reply.
        SpeechAnnouncer.shared.announce(bottleQuestion)
    }

    private func answerBottleQuestion(_ reply: BottleAmountReply) {
        switch reply {
        case .amount(let value, let unit):
            let amountML = (unit ?? settings.bottleUnit).toMilliliters(value)
            // Ignore implausible amounts (likely misheard) rather than logging them.
            guard amountML <= 1000 else { return }
            saveBottle(amountML: amountML)
            SpeechAnnouncer.shared.announce(String(localized: "Saved \(settings.bottleUnit.format(milliliters: amountML))."))
        case .all:
            saveBottle(amountML: settings.bottleSizeInMilliliters)
            SpeechAnnouncer.shared.announce(String(localized: "Saved the whole bottle."))
        case .cancel:
            isAskingBottleAmount = false
            SpeechAnnouncer.shared.announce(String(localized: "OK, keep feeding."))
        }
    }

    private func saveBottle(amountML: Double) {
        isAskingBottleAmount = false
        session.stop(.bottle, amountML: amountML, in: viewContext)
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
