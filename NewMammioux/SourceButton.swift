//
//  SourceButton.swift
//  NewMammioux
//
//  Created by Teresa Van Dusen on 8/29/20.
//

import SwiftUI

/// A large toggle for one feeding method, showing its timer (breast) or bottle size.
struct SourceButton: View {
    let feedingMethod: FeedingMethod
    let isActive: Bool
    let stopWatch: StopWatch
    /// Goal in minutes for a breast; ignored for the bottle.
    var goalMinutes: Int = 0
    /// Formatted bottle size, shown for the bottle.
    var bottleText: String = ""
    var action: () -> Void

    private var goalReached: Bool {
        goalMinutes > 0 && stopWatch.counter >= goalMinutes * 60
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(feedingMethod == .bottle ? "🍼" : "🤱")
                    .font(.system(size: 64))
                    // Mirror the left-side icon horizontally.
                    .rotationEffect(feedingMethod == .leftBreast ? .degrees(180) : .zero)
                    .rotation3DEffect(feedingMethod == .leftBreast ? .degrees(180) : .zero, axis: (x: 1, y: 0, z: 0))
                    .frame(height: 80)
                    .accessibilityHidden(true)

                if feedingMethod == .bottle {
                    Text(bottleText)
                        .font(.title2.bold())
                    Text(isActive ? "Tap when done" : "Bottle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(verbatim: stopWatch.stopWatchTime)
                        .font(isActive ? .title.bold() : .title3)
                        .monospacedDigit()
                        .foregroundStyle(goalReached ? .green : .primary)
                    Text("Goal \(goalMinutes) min")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ProgressView()
                    .opacity(isActive ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 190)
        }
        .buttonStyle(.plain)
        .opacity(isActive ? 1 : 0.6)
        .accessibilityLabel(feedingMethod.name)
        .accessibilityValue(feedingMethod == .bottle ? bottleText : stopWatch.stopWatchTime)
        .accessibilityHint(isActive ? Text("Stops this feeding") : Text("Starts feeding"))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

#Preview {
    HStack {
        SourceButton(feedingMethod: .leftBreast, isActive: true, stopWatch: StopWatch(), goalMinutes: 10) {}
        SourceButton(feedingMethod: .bottle, isActive: false, stopWatch: StopWatch(), bottleText: "2 oz") {}
        SourceButton(feedingMethod: .rightBreast, isActive: false, stopWatch: StopWatch(), goalMinutes: 10) {}
    }
}
