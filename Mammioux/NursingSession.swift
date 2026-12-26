//
//  NursingSession.swift
//  Mammioux
//
//  Created by Teresa Van Dusen on 8/13/20.
//

import AVFoundation
import CoreData
import Foundation
import Observation
import os

nonisolated enum FeedingMethod: Int16, CaseIterable, Sendable {
    case leftBreast
    case rightBreast
    case bottle

    var name: String {
        switch self {
        case .leftBreast:  return String(localized: "Left side")
        case .rightBreast: return String(localized: "Right side")
        case .bottle:      return String(localized: "Bottle")
        }
    }

    /// The other breast, or `nil` for a bottle.
    var oppositeSide: FeedingMethod? {
        switch self {
        case .leftBreast:  return .rightBreast
        case .rightBreast: return .leftBreast
        case .bottle:      return nil
        }
    }

    /// The breast to start the next feeding on: the opposite of the last breast used (left if none).
    static func nextSide(after lastSide: FeedingMethod?) -> FeedingMethod {
        lastSide?.oppositeSide ?? .leftBreast
    }
}

private let logger = Logger(subsystem: "com.mammioux.mammioux", category: "NursingSession")

/// Runs the live feeding: which method is active, a stopwatch per method, and logging to Core Data.
@MainActor
@Observable
final class NursingSession {
    private(set) var activeMethod: FeedingMethod?
    let stopWatchLS = StopWatch()
    let stopWatchRS = StopWatch()
    let stopWatchB = StopWatch()

    /// True when the timer song was silenced during the current feeding ("Quiet").
    private(set) var isMusicMuted = false

    /// Time of the most recent start or stop; used to reset timers when a new feeding begins.
    @ObservationIgnored private var lastActivity: Date?

    /// The breast to start the next feeding on, based on the most recent breast logged.
    static func suggestedSide(in context: NSManagedObjectContext) -> FeedingMethod {
        let request = NSFetchRequest<NursingEvent>(entityName: "NursingEvent")
        request.predicate = NSPredicate(
            format: "type == %d AND source != %d",
            EventType.startFeeding.rawValue, FeedingMethod.bottle.rawValue
        )
        request.sortDescriptors = [NSSortDescriptor(key: "timestamp", ascending: false)]
        request.fetchLimit = 1
        do {
            return FeedingMethod.nextSide(after: try context.fetch(request).first?.sourceType)
        } catch {
            logger.error("Failed to fetch the last feeding side: \(error.localizedDescription)")
            return FeedingMethod.nextSide(after: nil)
        }
    }

    /// Silences the timer song while the timer keeps running.
    func muteMusic() {
        guard activeMethod != nil else { return }
        isMusicMuted = true
        TimerSoundPlayer.shared.pause()
    }

    /// Resumes the timer song if a timer is running.
    func playMusic() {
        guard activeMethod != nil else { return }
        isMusicMuted = false
        TimerSoundPlayer.shared.play()
    }

    func stopWatch(for method: FeedingMethod) -> StopWatch {
        switch method {
        case .leftBreast:  return stopWatchLS
        case .rightBreast: return stopWatchRS
        case .bottle:      return stopWatchB
        }
    }

    /// Starts feeding with `method`, stopping whichever method was running.
    /// - Parameter bottleSizeML: Size of the bottle, logged when a bottle starts and used
    ///   as the amount if the bottle is stopped by switching to a breast.
    func start(_ method: FeedingMethod, bottleSizeML: Double, in context: NSManagedObjectContext, at now: Date = .now) {
        guard activeMethod != method else { return }

        if let active = activeMethod {
            finish(active, amountML: active == .bottle ? bottleSizeML : 0, in: context, at: now)
        }

        // Timers show this feeding's time per side; start fresh after a long break.
        if let lastActivity, now.timeIntervalSince(lastActivity) > FeedingSessionBuilder.sessionGap {
            FeedingMethod.allCases.forEach { stopWatch(for: $0).reset() }
        }

        log(.startFeeding, method, amountML: method == .bottle ? bottleSizeML : 0, at: now, in: context)
        stopWatch(for: method).start()
        activeMethod = method
        lastActivity = now
        // Stay quiet when switching sides if the song was silenced during this feeding.
        if !isMusicMuted { TimerSoundPlayer.shared.play() }
        save(context)
    }

    /// Stops `method` if it's running.
    /// - Parameter amountML: For a bottle, how much the baby drank.
    func stop(_ method: FeedingMethod, amountML: Double = 0, in context: NSManagedObjectContext, at now: Date = .now) {
        guard activeMethod == method else { return }
        finish(method, amountML: amountML, in: context, at: now)
        activeMethod = nil
        lastActivity = now
        isMusicMuted = false
        TimerSoundPlayer.shared.pause()
        save(context)
    }

    private func finish(_ method: FeedingMethod, amountML: Double, in context: NSManagedObjectContext, at now: Date) {
        stopWatch(for: method).pause()
        log(.stopFeeding, method, amountML: amountML, at: now, in: context)
    }

    private func log(_ kind: EventType, _ method: FeedingMethod, amountML: Double, at date: Date, in context: NSManagedObjectContext) {
        let event = NursingEvent(context: context)
        event.eventType = kind
        event.sourceType = method
        event.timestamp = date
        event.amount = Int16(clamping: Int(amountML.rounded()))
        event.unit = 0 // Amounts are stored in milliliters.
    }

    private func save(_ context: NSManagedObjectContext) {
        do {
            try context.save()
        } catch {
            logger.error("Failed to save feeding event: \(error.localizedDescription)")
        }
    }
}

/// Loops the timer song while a feeding is in progress.
@MainActor
final class TimerSoundPlayer {
    static let shared = TimerSoundPlayer()

    private let queuePlayer: AVQueuePlayer
    private let looper: AVPlayerLooper?

    private init() {
        let url = Bundle.main.url(forResource: "MammiouxTimerSong", withExtension: "m4a", subdirectory: "Images")
            ?? Bundle.main.url(forResource: "MammiouxTimerSong", withExtension: "m4a")
        if let url {
            let item = AVPlayerItem(asset: AVURLAsset(url: url))
            queuePlayer = AVQueuePlayer(items: [item])
            looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
        } else {
            logger.error("MammiouxTimerSong.m4a is missing from the app bundle")
            queuePlayer = AVQueuePlayer()
            looper = nil
        }
    }

    func play() { queuePlayer.play() }
    func pause() { queuePlayer.pause() }
}
