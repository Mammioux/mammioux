//
//  VolumeUnit.swift
//  NewMammioux
//

import Foundation

/// The unit used to enter and display bottle amounts. Amounts are always stored in milliliters.
nonisolated enum VolumeUnit: String, CaseIterable, Identifiable, Sendable {
    case milliliters = "ml"
    case fluidOunces = "oz"

    var id: String { rawValue }

    var localizedName: String {
        switch self {
        case .milliliters: return String(localized: "Milliliters")
        case .fluidOunces: return String(localized: "Ounces")
        }
    }

    var symbol: String { rawValue }

    private var unitVolume: UnitVolume {
        switch self {
        case .milliliters: return .milliliters
        case .fluidOunces: return .fluidOunces
        }
    }

    /// The increment used by the bottle-size stepper.
    var step: Double {
        switch self {
        case .milliliters: return 10
        case .fluidOunces: return 0.5
        }
    }

    var range: ClosedRange<Double> {
        switch self {
        case .milliliters: return 10...360
        case .fluidOunces: return 0.5...12
        }
    }

    /// Typical newborn bottle size for the first week (about 60 ml / 2 oz per feed).
    var recommendedBottleSize: Double {
        switch self {
        case .milliliters: return 60
        case .fluidOunces: return 2
        }
    }

    /// The default unit for the user's region.
    static var localeDefault: VolumeUnit {
        Locale.current.measurementSystem == .us ? .fluidOunces : .milliliters
    }

    func toMilliliters(_ value: Double) -> Double {
        Measurement(value: value, unit: unitVolume).converted(to: .milliliters).value
    }

    func fromMilliliters(_ milliliters: Double) -> Double {
        Measurement(value: milliliters, unit: UnitVolume.milliliters).converted(to: unitVolume).value
    }

    /// Rounds to the nearest stepper increment and clamps to `range`.
    func snapped(_ value: Double) -> Double {
        let rounded = (value / step).rounded() * step
        return min(max(rounded, range.lowerBound), range.upperBound)
    }

    /// Formats an amount already expressed in this unit, e.g. "2 oz" or "60 ml".
    func format(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...1)))
        return "\(number) \(symbol)"
    }

    /// Formats an amount stored in milliliters using this unit.
    func format(milliliters: Double) -> String {
        format(fromMilliliters(milliliters))
    }
}
