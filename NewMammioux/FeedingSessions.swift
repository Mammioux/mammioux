//
//  FeedingSessions.swift
//  NewMammioux
//

import CoreData
import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// A value snapshot of a logged `NursingEvent`.
nonisolated struct FeedingRecord: Sendable {
    var id: NSManagedObjectID?
    var method: FeedingMethod
    var kind: EventType
    var timestamp: Date
    /// Bottle amount in milliliters (0 for breastfeeding events).
    var amountML: Double
}

/// One feeding: how long the baby fed on each side and how much they drank from a bottle.
nonisolated struct FeedingSummary: Identifiable, Sendable {
    var start: Date
    var end: Date
    var leftSeconds: TimeInterval = 0
    var rightSeconds: TimeInterval = 0
    var bottleML: Double = 0
    var usedBottle = false
    var isInProgress = false
    /// The logged events that make up this feeding, used for deletion.
    var eventIDs: [NSManagedObjectID] = []

    var id: Date { start }
    var duration: TimeInterval { end.timeIntervalSince(start) }
}

/// Groups start/stop events into feeding sessions.
///
/// Rules:
/// - Starting one side implicitly stops any other side that is still running
///   (earlier versions of the app didn't log a stop when switching sides).
/// - A new feeding begins when nothing has happened for `sessionGap`.
/// - A start that was never stopped counts as in progress if it began within
///   `maxOpenDuration` of `now`; otherwise its length is unknown and it's ignored
///   (a bottle still counts with the size it was started with).
nonisolated enum FeedingSessionBuilder {
    static let sessionGap: TimeInterval = 30 * 60
    static let maxOpenDuration: TimeInterval = 2 * 60 * 60

    /// Returns sessions ordered oldest first.
    static func sessions(from records: [FeedingRecord], now: Date = .now) -> [FeedingSummary] {
        var sessions: [FeedingSummary] = []
        var current: FeedingSummary?
        var open: [FeedingMethod: FeedingRecord] = [:]
        var lastActivity = Date.distantPast

        func close(_ method: FeedingMethod, at end: Date, stopAmountML: Double?) {
            guard let start = open.removeValue(forKey: method) else { return }
            let seconds = max(0, end.timeIntervalSince(start.timestamp))
            switch method {
            case .leftBreast:
                current?.leftSeconds += seconds
            case .rightBreast:
                current?.rightSeconds += seconds
            case .bottle:
                let amount = (stopAmountML ?? 0) > 0 ? stopAmountML! : start.amountML
                current?.bottleML += amount
                current?.usedBottle = true
            }
        }

        /// Closes the current session; starts that were never stopped are abandoned.
        func finishAbandoned() {
            if let bottle = open[.bottle] {
                current?.bottleML += bottle.amountML
                current?.usedBottle = true
            }
            open.removeAll()
            if let finished = current { sessions.append(finished) }
            current = nil
        }

        for record in records.sorted(by: { $0.timestamp < $1.timestamp }) {
            guard record.kind != .pumpMilk else { continue }
            let idle = record.timestamp.timeIntervalSince(lastActivity)

            switch record.kind {
            case .startFeeding:
                let startsNewSession = current == nil
                    || (open.isEmpty && idle > sessionGap)
                    || (!open.isEmpty && idle > maxOpenDuration)
                if startsNewSession {
                    finishAbandoned()
                    current = FeedingSummary(start: record.timestamp, end: record.timestamp)
                }
                for method in Array(open.keys) {
                    close(method, at: record.timestamp, stopAmountML: nil)
                }
                open[record.method] = record

            case .stopFeeding:
                guard current != nil else { continue } // A stop with nothing to stop.
                close(record.method, at: record.timestamp, stopAmountML: record.amountML)

            case .pumpMilk:
                continue
            }

            lastActivity = record.timestamp
            current?.end = record.timestamp
            if let id = record.id { current?.eventIDs.append(id) }
        }

        // Starts that are still open at the end are either in progress or abandoned.
        if current != nil, !open.isEmpty {
            let stillRunning = open.values.allSatisfy { now.timeIntervalSince($0.timestamp) <= maxOpenDuration }
            if stillRunning {
                current?.isInProgress = true
                let lastEnd = current?.end ?? now
                current?.end = max(lastEnd, now)
                for method in Array(open.keys) where method != .bottle {
                    close(method, at: now, stopAmountML: nil)
                }
                if open[.bottle] != nil { current?.usedBottle = true }
                open.removeAll()
            }
        }
        finishAbandoned()
        return sessions
    }
}

// MARK: - Formatting

nonisolated extension TimeInterval {
    /// e.g. "12 min, 5 sec".
    var feedingDurationText: String {
        Duration.seconds(self.rounded())
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
    }
}

// MARK: - Sharing

/// The feeding log in shareable form: a CSV file for Mail/Files/AirDrop,
/// or plain text for apps such as Messages.
nonisolated struct FeedingLogExport: Transferable, Sendable {
    var sessions: [FeedingSummary]   // newest first
    var unit: VolumeUnit
    var babyName: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { export in
            Data(export.csv.utf8)
        }
        .suggestedFileName("Feeding Log.csv")

        ProxyRepresentation(exporting: \.text)
    }

    var title: String {
        babyName.isEmpty
            ? String(localized: "Feeding Log")
            : String(localized: "Feeding Log for \(babyName)")
    }

    var csv: String {
        let header = "Start,End,Left (min),Right (min),Bottle (\(unit.symbol))"
        let rows = sessions.map { session in
            [
                session.start.formatted(.iso8601),
                session.end.formatted(.iso8601),
                minutes(session.leftSeconds),
                minutes(session.rightSeconds),
                session.usedBottle
                    ? unit.fromMilliliters(session.bottleML).formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
                    : "",
            ].joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n") + "\n"
    }

    var text: String {
        var lines = [title, ""]
        for session in sessions {
            let when = session.start.formatted(date: .abbreviated, time: .shortened)
            lines.append(session.isInProgress
                         ? "\(when) (in progress)"
                         : "\(when) – \(session.duration.feedingDurationText)")
            if session.leftSeconds > 0 {
                lines.append("  " + String(localized: "Left: \(session.leftSeconds.feedingDurationText)"))
            }
            if session.rightSeconds > 0 {
                lines.append("  " + String(localized: "Right: \(session.rightSeconds.feedingDurationText)"))
            }
            if session.usedBottle {
                lines.append("  " + String(localized: "Bottle: \(unit.format(milliliters: session.bottleML))"))
            }
        }
        return lines.joined(separator: "\n")
    }

    private func minutes(_ seconds: TimeInterval) -> String {
        seconds > 0 ? (seconds / 60).formatted(.number.precision(.fractionLength(1)).grouping(.never)) : "0"
    }
}
