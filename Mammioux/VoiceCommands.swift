//
//  VoiceCommands.swift
//  Mammioux
//

import AVFoundation
import Foundation
import Observation
import Speech
import os

nonisolated private let logger = Logger(subsystem: "com.mammioux.mammioux", category: "VoiceCommands")

/// A spoken command the app reacts to while a parent's hands are busy.
nonisolated enum VoiceCommand: Equatable, Sendable {
    /// Start feeding on a side; `nil` means the suggested side.
    case start(FeedingMethod?)
    /// Switch the running breast timer to the other side.
    case changeSide
    /// Stop the running timer.
    case stop
    /// Silence the timer song; the timer keeps running.
    case quiet
    /// Resume the timer song.
    case play
    /// Start a bottle feed.
    case bottle

    /// Spoken phrases (lowercase words) for each command. Multi-word phrases come first so
    /// "change side" wins over any single word it contains.
    private static let phrases: [(words: [String], command: VoiceCommand)] = [
        (["start", "left"], .start(.leftBreast)),
        (["start", "right"], .start(.rightBreast)),
        (["start", "bottle"], .bottle),
        (["start", "the", "left"], .start(.leftBreast)),
        (["start", "the", "right"], .start(.rightBreast)),
        (["start", "the", "bottle"], .bottle),
        (["left", "side"], .start(.leftBreast)),
        (["right", "side"], .start(.rightBreast)),
        (["start"], .start(nil)),
        (["change", "side"], .changeSide),
        (["change", "sides"], .changeSide),
        (["switch", "side"], .changeSide),
        (["switch", "sides"], .changeSide),
        (["other", "side"], .changeSide),
        (["switch"], .changeSide),
        (["stop"], .stop),
        (["quiet"], .quiet),
        (["quite"], .quiet), // Common mis-transcription of "quiet".
        (["mute"], .quiet),
        (["play"], .play),
        (["bottle"], .bottle),
    ]

    /// The commands spoken in `transcript`, in the order they were said.
    static func commands(in transcript: String) -> [VoiceCommand] {
        let words = transcript.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }

        var commands: [VoiceCommand] = []
        var index = 0
        while index < words.count {
            if let match = phrases.first(where: { words[index...].starts(with: $0.words) }) {
                commands.append(match.command)
                index += match.words.count
            } else {
                index += 1
            }
        }
        return commands
    }
}

/// A spoken answer to "How much did your baby drink?".
nonisolated enum BottleAmountReply: Equatable, Sendable {
    /// An amount; `unit` is set when the speaker named one ("2 ounces").
    case amount(Double, unit: VolumeUnit?)
    /// The whole bottle ("all of it").
    case all
    /// Close the question and keep feeding.
    case cancel

    private static let milliliterWords: Set = ["ml", "mls", "milliliter", "milliliters", "millilitre", "millilitres"]
    private static let ounceWords: Set = ["oz", "ounce", "ounces"]
    private static let allPhrases = [["all"], ["everything"], ["whole", "bottle"], ["full", "bottle"]]
    private static let cancelPhrases = [["cancel"], ["keep", "feeding"], ["never", "mind"], ["not", "done"]]

    /// Parses `transcript`, or returns `nil` if it isn't an answer (e.g. the app's own question echoed back).
    static func parse(_ transcript: String) -> BottleAmountReply? {
        let words = transcript.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }

        if let value = number(in: transcript, words: words), value > 0 {
            let unit: VolumeUnit? = words.contains(where: milliliterWords.contains) ? .milliliters
                : words.contains(where: ounceWords.contains) ? .fluidOunces
                : nil
            return .amount(value, unit: unit)
        }
        if contains(allPhrases, in: words) { return .all }
        if contains(cancelPhrases, in: words) { return .cancel }
        return nil
    }

    /// The first number, written as digits ("60", "2.5") or spelled out ("sixty", "two").
    private static func number(in transcript: String, words: [String]) -> Double? {
        if let match = transcript.firstMatch(of: /\d+(?:\.\d+)?/), let value = Double(match.output) {
            return value
        }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.numberStyle = .spellOut
        // Try the longest run of words at each position, so "twenty five" beats "twenty".
        for start in words.indices {
            for end in stride(from: min(words.count, start + 4), to: start, by: -1) {
                // Hyphenated first: the formatter reads "twenty five" as 2005 but "twenty-five" as 25.
                let run = words[start..<end]
                if let value = formatter.number(from: run.joined(separator: "-"))
                    ?? formatter.number(from: run.joined(separator: " ")) {
                    return value.doubleValue
                }
            }
        }
        return nil
    }

    private static func contains(_ phrases: [[String]], in words: [String]) -> Bool {
        words.indices.contains { index in phrases.contains { words[index...].starts(with: $0) } }
    }
}

/// Listens to the microphone and reports `VoiceCommand`s using on-device speech recognition.
@MainActor
@Observable
final class VoiceCommandListener {
    enum State: Equatable {
        case idle
        case starting
        case listening
        case unavailable
    }

    private(set) var state: State = .idle

    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var analyzer: SpeechAnalyzer?
    @ObservationIgnored private var inputContinuation: AsyncStream<AnalyzerInput>.Continuation?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    /// Incremented on every start/stop so a slow start that was cancelled doesn't finish.
    @ObservationIgnored private var generation = 0

    /// Uses the speaker so announcements and the timer song stay audible while the mic is on.
    static func configureAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            try session.setActive(true)
        } catch {
            logger.error("Couldn't configure the audio session: \(error.localizedDescription)")
        }
    }

    /// Starts listening, asking for microphone access if needed. Does nothing if already listening.
    /// - Parameter onTranscript: Called with each finalized phrase heard.
    func start(onTranscript: @escaping @MainActor (String) -> Void) async {
        if state == .listening, audioEngine?.isRunning == true { return }
        if state == .starting { return }
        stop()

        generation += 1
        let startGeneration = generation
        state = .starting
        logger.info("Voice commands: starting")

        do {
            guard await AVAudioApplication.requestRecordPermission() else {
                logger.notice("Microphone access denied; voice commands are off")
                state = .unavailable
                return
            }

            // Commands are English words, so recognize English even on devices set to another language.
            let preferred = Locale.current.language.languageCode == .english ? Locale.current : Locale(identifier: "en-US")
            guard let locale = await DictationTranscriber.supportedLocale(equivalentTo: preferred) else {
                logger.error("No speech recognition support for \(preferred.identifier)")
                state = .unavailable
                return
            }
            logger.info("Voice commands: microphone allowed; locale \(locale.identifier, privacy: .public)")

            let transcriber = DictationTranscriber(
                locale: locale,
                contentHints: [.shortForm, .farField],
                transcriptionOptions: [],
                reportingOptions: [.frequentFinalization],
                attributeOptions: []
            )
            if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
                logger.info("Voice commands: downloading speech model")
                try await request.downloadAndInstall()
            }
            logger.info("Voice commands: speech model installed")
            guard let analyzerFormat = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else {
                logger.error("Speech recognition assets aren't available")
                state = .unavailable
                return
            }
            logger.info("Voice commands: analyzer format \(analyzerFormat.description, privacy: .public)")
            guard generation == startGeneration else { return } // Stopped while we were waiting.

            Self.configureAudioSession()

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let inputFormat = inputNode.outputFormat(forBus: 0)
            guard inputFormat.sampleRate > 0,
                  let forwarder = AudioBufferForwarder(from: inputFormat, to: analyzerFormat) else {
                logger.error("No usable microphone input")
                state = .unavailable
                return
            }

            logger.info("Voice commands: mic format \(inputFormat.description, privacy: .public)")

            let analyzer = SpeechAnalyzer(modules: [transcriber])
            try await analyzer.start(inputSequence: forwarder.inputs)
            logger.info("Voice commands: analyzer started")
            guard generation == startGeneration else {
                await analyzer.cancelAndFinishNow()
                return
            }

            inputNode.installTap(onBus: 0, bufferSize: 4096, format: inputFormat, block: forwarder.makeTapBlock())
            engine.prepare()
            try engine.start()

            audioEngine = engine
            self.analyzer = analyzer
            inputContinuation = forwarder.continuation

            // Act on finalized phrases only; volatile results would fire the same command repeatedly.
            tasks.append(Task {
                do {
                    for try await result in transcriber.results where result.isFinal {
                        let text = String(result.text.characters)
                        #if DEBUG
                        logger.debug("Voice commands heard: \(text, privacy: .public)")
                        #endif
                        onTranscript(text)
                    }
                } catch is CancellationError {
                } catch {
                    logger.error("Speech recognition stopped: \(error.localizedDescription)")
                }
            })

            // Route changes (e.g. headphones) stop the engine; restart to pick up the new input.
            tasks.append(Task { [weak self] in
                for await _ in NotificationCenter.default.notifications(named: .AVAudioEngineConfigurationChange, object: engine) {
                    guard let self else { return }
                    await self.start(onTranscript: onTranscript)
                    return
                }
            })

            state = .listening
            logger.info("Voice commands: listening")
        } catch {
            logger.error("Couldn't start voice commands: \(error.localizedDescription)")
            if generation == startGeneration {
                stop()
                state = .unavailable
            }
        }
    }

    func stop() {
        generation += 1
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        if let audioEngine {
            audioEngine.inputNode.removeTap(onBus: 0)
            audioEngine.stop()
        }
        audioEngine = nil
        inputContinuation?.finish()
        inputContinuation = nil
        if let analyzer {
            Task { await analyzer.cancelAndFinishNow() }
        }
        analyzer = nil
        state = .idle
    }
}

/// Converts microphone buffers to the analyzer's format and feeds them to the speech analyzer.
///
/// The tap runs on a real-time audio thread, so this type is deliberately not main-actor isolated.
nonisolated private final class AudioBufferForwarder: @unchecked Sendable {
    let inputs: AsyncStream<AnalyzerInput>
    let continuation: AsyncStream<AnalyzerInput>.Continuation
    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat
    private var hasForwardedAudio = false

    init?(from inputFormat: AVAudioFormat, to outputFormat: AVAudioFormat) {
        guard let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else { return nil }
        self.converter = converter
        self.outputFormat = outputFormat
        (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self, bufferingPolicy: .bufferingNewest(64))
    }

    func makeTapBlock() -> AVAudioNodeTapBlock {
        { [self] buffer, _ in forward(buffer) }
    }

    private func forward(_ buffer: AVAudioPCMBuffer) {
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let converted = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return }

        var suppliedInput = false
        var error: NSError?
        let status = converter.convert(to: converted, error: &error) { _, inputStatus in
            if suppliedInput {
                inputStatus.pointee = .noDataNow
                return nil
            }
            suppliedInput = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, converted.frameLength > 0 else {
            if let error { logger.error("Voice commands: audio conversion failed: \(error.localizedDescription, privacy: .public)") }
            return
        }
        if !hasForwardedAudio {
            hasForwardedAudio = true // Only touched on the audio thread.
            logger.info("Voice commands: receiving microphone audio")
        }
        continuation.yield(AnalyzerInput(buffer: converted))
    }
}

/// Speaks short messages, such as which side to start feeding on.
@MainActor
final class SpeechAnnouncer {
    static let shared = SpeechAnnouncer()

    private let synthesizer = AVSpeechSynthesizer()

    func announce(_ text: String) {
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.bestVoice()
        // A touch slower than normal for a calmer delivery.
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        synthesizer.speak(utterance)
    }

    /// The most natural-sounding installed voice for the app's language.
    ///
    /// Prefers Premium, then Enhanced voices (downloadable in Settings › Accessibility ›
    /// Spoken Content › Voices), then the user's region; skips novelty voices.
    /// Looked up on each announcement so newly downloaded voices are picked up.
    static func bestVoice() -> AVSpeechSynthesisVoice? {
        // Speak in the language the app's text is shown in, with the user's regional accent if available.
        let language = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en").language.languageCode?.identifier ?? "en"
        let regional = Locale.current.region.map { "\(language)-\($0.identifier)" } ?? language

        let candidates = AVSpeechSynthesisVoice.speechVoices().filter { voice in
            voice.language.hasPrefix(language)
                && !voice.voiceTraits.contains(.isNoveltyVoice)
                && !voice.voiceTraits.contains(.isPersonalVoice)
        }
        let best = candidates.max { score($0, regional: regional) < score($1, regional: regional) }
        if let best {
            logger.info("Speaking with \(best.name, privacy: .public) (\(best.language, privacy: .public), quality \(best.quality.rawValue))")
        }
        return best ?? AVSpeechSynthesisVoice(language: regional)
    }

    private static func score(_ voice: AVSpeechSynthesisVoice, regional: String) -> Int {
        voice.quality.rawValue * 10 + (voice.language == regional ? 1 : 0)
    }
}
