//
//  NursingLog.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/28/20.
//

import CoreData

nonisolated enum EventType: Int16, Sendable {
    case startFeeding
    case stopFeeding
    case pumpMilk

    var name: String {
        switch self {
        case .startFeeding: return "start"
        case .stopFeeding:  return "stop"
        case .pumpMilk:     return "pump"
        }
    }
}

extension NursingEvent {
    var eventType: EventType {
        get { EventType(rawValue: type) ?? .startFeeding }
        set { type = newValue.rawValue }
    }

    var sourceType: FeedingMethod {
        get { FeedingMethod(rawValue: source) ?? .leftBreast }
        set { source = newValue.rawValue }
    }

    /// A value snapshot of this event for building feeding sessions.
    ///
    /// Bottle amounts are stored in milliliters.
    var record: FeedingRecord {
        FeedingRecord(
            id: objectID,
            method: sourceType,
            kind: eventType,
            timestamp: timestamp ?? .distantPast,
            amountML: Double(amount)
        )
    }
}
