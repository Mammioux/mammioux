//
//  StopWatch.swift
//  NewMammioux
//
//  Originally based on a ProgrammingWithSwift stopwatch sample (2020/05/24).
//

import Foundation
import Observation

/// A one-second resolution stopwatch driven by a Swift concurrency task.
@MainActor
@Observable
final class StopWatch {
    /// Elapsed seconds.
    var counter: Int = 0

    /// Elapsed time formatted as `mm:ss`.
    var stopWatchTime = "00:00"

    private(set) var paused = true

    @ObservationIgnored
    private var tickTask: Task<Void, Never>?

    func start() {
        guard paused else { return }
        paused = false

        // Ticks immediately, then once per second, until paused.
        tickTask = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    func pause() {
        guard !paused else { return }
        paused = true
        tickTask?.cancel()
        tickTask = nil
    }

    func reset() {
        stopWatchTime = "00:00"
        counter = 0
    }

    func isPaused() -> Bool {
        paused
    }

    private func tick() {
        counter += 1
        stopWatchTime = StopWatch.convertCountToTimeString(counter: counter)
    }
}

extension StopWatch {
    nonisolated static func convertCountToTimeString(counter: Int) -> String {
        let seconds = counter % 60
        let minutes = counter / 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
