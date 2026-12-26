//
//  UserSettings.swift
//  Mammioux
//
//  Created by Teresa Van Dusen on 8/18/20.
//

import Foundation
import Observation

/// User preferences persisted in `UserDefaults`.
@MainActor
@Observable
final class UserSettings {
    static let shared = UserSettings()

    /// Default goal per breast. WHO advises feeding on demand and letting the baby finish
    /// the first breast; WHO-hosted IMCI counselling material suggests at least 10 minutes per breast.
    static let recommendedMinutesPerSide = 10
    static let minutesRange = 1...60

    private enum Key {
        static let babyName = "babyName"
        static let leftSideMinutes = "leftSideMinutes"
        static let rightSideMinutes = "rightSideMinutes"
        static let bottleSize = "bottleSize"
        static let bottleUnit = "bottleUnit"
        static let voiceCommandsEnabled = "voiceCommandsEnabled"
        static let announcesSide = "announcesSide"
        // Keys written by earlier versions of the app (string values).
        static let legacyLeftLimit = "lsTimeLimit"
        static let legacyRightLimit = "rsTimeLimit"
        static let legacyBottleAmount = "bottleAmount"
    }

    @ObservationIgnored private let defaults: UserDefaults

    var babyName: String {
        didSet { defaults.set(babyName, forKey: Key.babyName) }
    }

    /// Goal for the left breast, in minutes.
    var leftSideMinutes: Int {
        didSet { defaults.set(leftSideMinutes, forKey: Key.leftSideMinutes) }
    }

    /// Goal for the right breast, in minutes.
    var rightSideMinutes: Int {
        didSet { defaults.set(rightSideMinutes, forKey: Key.rightSideMinutes) }
    }

    /// Unit used to enter and display bottle amounts. Changing it converts `bottleSize`.
    var bottleUnit: VolumeUnit {
        didSet {
            defaults.set(bottleUnit.rawValue, forKey: Key.bottleUnit)
            if oldValue != bottleUnit {
                bottleSize = bottleUnit.snapped(bottleUnit.fromMilliliters(oldValue.toMilliliters(bottleSize)))
            }
        }
    }

    /// Bottle size, expressed in `bottleUnit`.
    var bottleSize: Double {
        didSet { defaults.set(bottleSize, forKey: Key.bottleSize) }
    }

    var bottleSizeInMilliliters: Double {
        bottleUnit.toMilliliters(bottleSize)
    }

    /// Listen for spoken commands such as "change side" while the app is open.
    var voiceCommandsEnabled: Bool {
        didSet { defaults.set(voiceCommandsEnabled, forKey: Key.voiceCommandsEnabled) }
    }

    /// Say which side to start on when the app is opened.
    var announcesSide: Bool {
        didSet { defaults.set(announcesSide, forKey: Key.announcesSide) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        babyName = defaults.string(forKey: Key.babyName) ?? ""
        voiceCommandsEnabled = defaults.object(forKey: Key.voiceCommandsEnabled) as? Bool ?? true
        announcesSide = defaults.object(forKey: Key.announcesSide) as? Bool ?? true

        let unit = defaults.string(forKey: Key.bottleUnit).flatMap(VolumeUnit.init(rawValue:)) ?? .localeDefault
        bottleUnit = unit

        leftSideMinutes = Self.minutes(defaults, key: Key.leftSideMinutes, legacyKey: Key.legacyLeftLimit)
        rightSideMinutes = Self.minutes(defaults, key: Key.rightSideMinutes, legacyKey: Key.legacyRightLimit)

        if defaults.object(forKey: Key.bottleSize) != nil {
            bottleSize = unit.snapped(defaults.double(forKey: Key.bottleSize))
        } else if let legacy = defaults.string(forKey: Key.legacyBottleAmount).flatMap(Double.init),
                  unit.range.contains(legacy) {
            bottleSize = legacy
        } else {
            bottleSize = unit.recommendedBottleSize
        }
    }

    /// Resets the feeding goals and bottle size to the recommended newborn values.
    func restoreRecommendedDefaults() {
        leftSideMinutes = Self.recommendedMinutesPerSide
        rightSideMinutes = Self.recommendedMinutesPerSide
        bottleSize = bottleUnit.recommendedBottleSize
    }

    private static func minutes(_ defaults: UserDefaults, key: String, legacyKey: String) -> Int {
        if defaults.object(forKey: key) != nil {
            return defaults.integer(forKey: key).clamped(to: minutesRange)
        }
        if let legacy = defaults.string(forKey: legacyKey).flatMap(Int.init), minutesRange.contains(legacy) {
            return legacy
        }
        return recommendedMinutesPerSide
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
