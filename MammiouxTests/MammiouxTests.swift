//
//  MammiouxTests.swift
//  MammiouxTests
//
//  Created by Teresa Van Dusen on 8/11/20.
//

import Foundation
import Testing
@testable import Mammioux

struct StopWatchFormattingTests {
    @Test(arguments: [
        (0, "00:00"),
        (9, "00:09"),
        (60, "01:00"),
        (754, "12:34"),
    ])
    func formatsCounter(counter: Int, expected: String) {
        #expect(StopWatch.convertCountToTimeString(counter: counter) == expected)
    }
}

@MainActor
struct StopWatchTests {
    @Test func resetClearsCounterAndDisplay() {
        let stopWatch = StopWatch()
        stopWatch.counter = 42
        stopWatch.reset()
        #expect(stopWatch.counter == 0)
        #expect(stopWatch.stopWatchTime == "00:00")
    }

    @Test func startAndPauseToggleState() {
        let stopWatch = StopWatch()
        #expect(stopWatch.isPaused())
        stopWatch.start()
        #expect(!stopWatch.isPaused())
        stopWatch.pause()
        #expect(stopWatch.isPaused())
    }
}

// MARK: - Feeding sessions

struct FeedingSessionBuilderTests {
    private let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    private func record(_ kind: EventType, _ method: FeedingMethod, _ minutes: Double, ml: Double = 0) -> FeedingRecord {
        FeedingRecord(id: nil, method: method, kind: kind, timestamp: at(minutes), amountML: ml)
    }

    @Test func leftThenRightIsOneSessionWithTimePerSide() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
            record(.stopFeeding, .leftBreast, 12),
            record(.startFeeding, .rightBreast, 13),
            record(.stopFeeding, .rightBreast, 21),
        ], now: at(500))

        #expect(sessions.count == 1)
        #expect(sessions[0].leftSeconds == 12 * 60)
        #expect(sessions[0].rightSeconds == 8 * 60)
        #expect(sessions[0].duration == 21 * 60)
        #expect(!sessions[0].usedBottle)
        #expect(!sessions[0].isInProgress)
    }

    @Test func switchingSidesWithoutStopEndsThePreviousSide() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
            record(.startFeeding, .rightBreast, 10),
            record(.stopFeeding, .rightBreast, 15),
        ], now: at(500))

        #expect(sessions.count == 1)
        #expect(sessions[0].leftSeconds == 10 * 60)
        #expect(sessions[0].rightSeconds == 5 * 60)
    }

    @Test func longBreakStartsANewSession() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
            record(.stopFeeding, .leftBreast, 10),
            record(.startFeeding, .rightBreast, 180),
            record(.stopFeeding, .rightBreast, 190),
        ], now: at(500))

        #expect(sessions.count == 2)
        #expect(sessions[0].leftSeconds == 10 * 60)
        #expect(sessions[1].rightSeconds == 10 * 60)
    }

    @Test func longSingleFeedIsNotSplit() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
            record(.stopFeeding, .leftBreast, 45),
        ], now: at(500))

        #expect(sessions.count == 1)
        #expect(sessions[0].leftSeconds == 45 * 60)
    }

    @Test func bottleUsesAmountDrunk() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .bottle, 0, ml: 60),
            record(.stopFeeding, .bottle, 15, ml: 45),
        ], now: at(500))

        #expect(sessions.count == 1)
        #expect(sessions[0].usedBottle)
        #expect(sessions[0].bottleML == 45)
    }

    @Test func bottleStoppedBySwitchingUsesBottleSize() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .bottle, 0, ml: 60),
            record(.startFeeding, .leftBreast, 10),
            record(.stopFeeding, .leftBreast, 20),
        ], now: at(500))

        #expect(sessions[0].bottleML == 60)
        #expect(sessions[0].leftSeconds == 10 * 60)
    }

    @Test func openStartIsInProgress() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
        ], now: at(5))

        #expect(sessions.count == 1)
        #expect(sessions[0].isInProgress)
        #expect(sessions[0].leftSeconds == 5 * 60)
    }

    @Test func abandonedStartIsIgnored() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
        ], now: at(24 * 60))

        #expect(sessions.count == 1)
        #expect(!sessions[0].isInProgress)
        #expect(sessions[0].leftSeconds == 0)
    }

    @Test func exportContainsOneCSVRowPerSession() {
        let sessions = FeedingSessionBuilder.sessions(from: [
            record(.startFeeding, .leftBreast, 0),
            record(.stopFeeding, .leftBreast, 12),
            record(.startFeeding, .bottle, 13, ml: 60),
            record(.stopFeeding, .bottle, 20, ml: 59.1471),
        ], now: at(500))
        let export = FeedingLogExport(sessions: sessions, unit: .fluidOunces, babyName: "Emma")

        let lines = export.csv.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines[0] == "Start,End,Left (min),Right (min),Bottle (oz)")
        #expect(lines[1].hasSuffix(",12.0,0,2"))
        #expect(export.text.hasPrefix("Feeding Log for Emma"))
    }
}

// MARK: - Settings

@MainActor
struct UserSettingsTests {
    private func makeDefaults() -> UserDefaults {
        let name = "UserSettingsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func freshInstallUsesRecommendedDefaults() {
        let settings = UserSettings(defaults: makeDefaults())
        #expect(settings.babyName.isEmpty)
        #expect(settings.leftSideMinutes == 10)
        #expect(settings.rightSideMinutes == 10)
        #expect(settings.bottleSize == settings.bottleUnit.recommendedBottleSize)
    }

    @Test func valuesPersist() {
        let defaults = makeDefaults()
        let settings = UserSettings(defaults: defaults)
        settings.leftSideMinutes = 15
        settings.bottleUnit = .fluidOunces
        settings.bottleSize = 3

        let reloaded = UserSettings(defaults: defaults)
        #expect(reloaded.leftSideMinutes == 15)
        #expect(reloaded.bottleUnit == .fluidOunces)
        #expect(reloaded.bottleSize == 3)
    }

    @Test func changingUnitConvertsBottleSize() {
        let settings = UserSettings(defaults: makeDefaults())
        settings.bottleUnit = .fluidOunces
        settings.bottleSize = 2
        settings.bottleUnit = .milliliters
        #expect(settings.bottleSize == 60)
        settings.bottleUnit = .fluidOunces
        #expect(settings.bottleSize == 2)
    }

    @Test func migratesLegacyStringSettings() {
        let defaults = makeDefaults()
        defaults.set("12", forKey: "lsTimeLimit")
        defaults.set("", forKey: "rsTimeLimit")
        defaults.set("oz", forKey: "bottleUnit")
        defaults.set("3", forKey: "bottleAmount")

        let settings = UserSettings(defaults: defaults)
        #expect(settings.leftSideMinutes == 12)
        #expect(settings.rightSideMinutes == 10)
        #expect(settings.bottleUnit == .fluidOunces)
        #expect(settings.bottleSize == 3)
    }

    @Test func restoreRecommendedDefaults() {
        let settings = UserSettings(defaults: makeDefaults())
        settings.leftSideMinutes = 30
        settings.rightSideMinutes = 5
        settings.bottleSize = settings.bottleUnit.range.upperBound
        settings.restoreRecommendedDefaults()
        #expect(settings.leftSideMinutes == 10)
        #expect(settings.rightSideMinutes == 10)
        #expect(settings.bottleSize == settings.bottleUnit.recommendedBottleSize)
    }

    @Test func voiceFeaturesDefaultOnAndPersist() {
        let defaults = makeDefaults()
        let settings = UserSettings(defaults: defaults)
        #expect(settings.voiceCommandsEnabled)
        #expect(settings.announcesSide)

        settings.voiceCommandsEnabled = false
        settings.announcesSide = false
        let reloaded = UserSettings(defaults: defaults)
        #expect(!reloaded.voiceCommandsEnabled)
        #expect(!reloaded.announcesSide)
    }
}

// MARK: - Voice

struct VoiceCommandParsingTests {
    @Test(arguments: [
        ("Change side", [VoiceCommand.changeSide]),
        ("change sides please", [.changeSide]),
        ("Switch.", [.changeSide]),
        ("other side", [.changeSide]),
        ("Stop", [.stop]),
        ("Quiet", [.quiet]),
        ("quite", [.quiet]),
        ("Play", [.play]),
        ("Bottle!", [.bottle]),
        ("change side and then stop", [.changeSide, .stop]),
        ("Start", [.start(nil)]),
        ("start left", [.start(.leftBreast)]),
        ("Start the right side", [.start(.rightBreast)]),
        ("right side", [.start(.rightBreast)]),
        ("start bottle", [.bottle]),
        ("the baby is sleeping", []),
        ("", []),
    ])
    func parsesCommands(transcript: String, expected: [VoiceCommand]) {
        #expect(VoiceCommand.commands(in: transcript) == expected)
    }
}

struct BottleAmountReplyTests {
    @Test(arguments: [
        ("60", BottleAmountReply.amount(60, unit: nil)),
        ("60 ml", .amount(60, unit: .milliliters)),
        ("About 2.5 ounces", .amount(2.5, unit: .fluidOunces)),
        ("sixty milliliters", .amount(60, unit: .milliliters)),
        ("twenty five", .amount(25, unit: nil)),
        ("one hundred twenty ml", .amount(120, unit: .milliliters)),
        ("two ounces", .amount(2, unit: .fluidOunces)),
        ("All of it", .all),
        ("the whole bottle", .all),
        ("Cancel", .cancel),
        ("keep feeding", .cancel),
    ])
    func parsesReplies(transcript: String, expected: BottleAmountReply) {
        #expect(BottleAmountReply.parse(transcript) == expected)
    }

    @Test func ignoresTheQuestionItself() {
        #expect(BottleAmountReply.parse("How much did your baby drink?") == nil)
        #expect(BottleAmountReply.parse("How much did Emma drink?") == nil)
    }
}

struct NextSideTests {
    @Test func alternatesFromLastSide() {
        #expect(FeedingMethod.nextSide(after: .leftBreast) == .rightBreast)
        #expect(FeedingMethod.nextSide(after: .rightBreast) == .leftBreast)
        #expect(FeedingMethod.nextSide(after: nil) == .leftBreast)
    }
}

@MainActor
struct NursingSessionVoiceTests {
    private let context = PersistenceController(inMemory: true).container.viewContext

    @Test func suggestsOppositeOfLastBreastIgnoringBottles() {
        let session = NursingSession()
        #expect(NursingSession.suggestedSide(in: context) == .leftBreast)

        let t0 = Date(timeIntervalSinceReferenceDate: 800_000_000)
        session.start(.leftBreast, bottleSizeML: 60, in: context, at: t0)
        session.start(.rightBreast, bottleSizeML: 60, in: context, at: t0.addingTimeInterval(600))
        session.start(.bottle, bottleSizeML: 60, in: context, at: t0.addingTimeInterval(1200))
        session.stop(.bottle, amountML: 60, in: context, at: t0.addingTimeInterval(1500))

        #expect(NursingSession.suggestedSide(in: context) == .leftBreast)
    }

    @Test func quietLastsUntilTheFeedingStops() {
        let session = NursingSession()
        session.muteMusic()
        #expect(!session.isMusicMuted) // Nothing to silence without a running timer.

        session.start(.leftBreast, bottleSizeML: 60, in: context)
        session.muteMusic()
        #expect(session.isMusicMuted)

        session.start(.rightBreast, bottleSizeML: 60, in: context)
        #expect(session.isMusicMuted) // Changing side keeps the song silenced.

        session.playMusic()
        #expect(!session.isMusicMuted)

        session.muteMusic()
        session.stop(.rightBreast, in: context)
        #expect(!session.isMusicMuted)
    }
}
