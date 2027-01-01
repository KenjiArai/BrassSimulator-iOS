import Foundation
import AVFoundation
import BrassCore

// The audio player's sample clock is the only source of elapsed playback time.
// PCM rendering is restricted to short practice scores in this working skeleton.
@MainActor
final class AudioPlaybackService: PlaybackService {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)
    private var continuation: AsyncStream<PlaybackSnapshot>.Continuation?
    private var pollingTask: Task<Void, Never>?
    private var sessionID = UUID()
    private var basePosition: TimeInterval = 0
    private var position: TimeInterval = 0
    private var duration: TimeInterval = 0
    private var status: PlaybackStatus = .stopped

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func start(timeline: PerformanceTimeline, position requestedPosition: TimeInterval) throws -> PlaybackSession {
        _ = stop()
        guard timeline.duration <= 120 else { throw AudioError.scoreTooLong }
        guard requestedPosition.isFinite else { throw AudioError.invalidPosition }
        let start = min(max(requestedPosition, 0), timeline.duration)
        guard start < timeline.duration else { throw AudioError.invalidPosition }
        let buffer = try render(timeline, from: start)
        let id = UUID()
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
            try AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try engine.start()
        } catch {
            engine.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            throw error
        }

        sessionID = id
        basePosition = start
        position = start
        duration = timeline.duration
        status = .playing
        let pair = AsyncStream<PlaybackSnapshot>.makeStream(bufferingPolicy: .bufferingNewest(1))
        continuation = pair.continuation
        player.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor [weak self] in self?.complete(id: id) }
        }
        player.play()
        pollingTask = Task { @MainActor [weak self] in
            while Task.isCancelled == false {
                do { try await Task.sleep(nanoseconds: 16_666_667) } catch { return }
                guard let self, self.sessionID == id, self.status == .playing else { return }
                self.poll()
            }
        }
        return PlaybackSession(initialSnapshot: snapshot, events: pair.stream)
    }

    func pause() -> PlaybackSnapshot {
        guard status == .playing else { return snapshot }
        readClock()
        finish(status: .paused, position: position)
        return snapshot
    }

    func stop() -> PlaybackSnapshot {
        finish(status: .stopped, position: 0)
        return snapshot
    }

    private var snapshot: PlaybackSnapshot {
        PlaybackSnapshot(sessionID: sessionID, position: position, status: status)
    }

    private func readClock() {
        guard let renderTime = player.lastRenderTime,
              let time = player.playerTime(forNodeTime: renderTime), time.sampleRate > 0 else { return }
        let elapsed = max(0, Double(time.sampleTime) / time.sampleRate)
        position = min(duration, max(position, basePosition + elapsed))
    }

    private func poll() {
        guard engine.isRunning else {
            finish(status: .failed(String(localized: "Audio was interrupted.")), position: position)
            return
        }
        readClock()
        continuation?.yield(snapshot)
    }

    private func complete(id: UUID) {
        guard sessionID == id, status == .playing else { return }
        finish(status: .finished, position: duration)
    }

    private func finish(status: PlaybackStatus, position: TimeInterval) {
        self.status = status
        self.position = position
        pollingTask?.cancel()
        pollingTask = nil
        continuation?.yield(snapshot)
        continuation?.finish()
        continuation = nil
        // Invalidate callbacks before stopping the node.
        sessionID = UUID()
        player.stop()
        engine.stop()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func render(_ timeline: PerformanceTimeline, from start: TimeInterval) throws -> AVAudioPCMBuffer {
        guard let format else { throw AudioError.bufferAllocation }
        let rate = format.sampleRate
        let frames = max(1, Int(ceil((timeline.duration - start) * rate)))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
              let samples = buffer.floatChannelData?[0] else { throw AudioError.bufferAllocation }
        buffer.frameLength = AVAudioFrameCount(frames)
        for i in 0..<frames { samples[i] = 0 }
        for note in timeline.notes where note.endTime > start {
            let first = max(0, Int(ceil((note.startTime - start) * rate)))
            let last = min(frames, Int(ceil((note.endTime - start) * rate)))
            guard first < last else { continue }
            let frequency = note.pitch.frequency
            let gain = 0.25 * Double(note.velocity) / 127
            let harmonics: [Double] = [1, 0.45, 0.23, 0.12]
            for index in first..<last {
                let t = start + Double(index) / rate - note.startTime
                let attack = min(1, max(0, t / 0.018))
                let release = min(1, max(0, (note.duration - t) / 0.035))
                var wave = 0.0
                for (offset, amplitude) in harmonics.enumerated() {
                    let partial = frequency * Double(offset + 1)
                    if partial < rate / 2 {
                        wave += amplitude * sin(2 * Double.pi * partial * t)
                    }
                }
                samples[index] = Float(wave * gain * min(attack, release))
            }
        }
        return buffer
    }

    private enum AudioError: LocalizedError {
        case scoreTooLong, invalidPosition, bufferAllocation
        var errorDescription: String? {
            switch self {
            case .scoreTooLong: return String(localized: "This demo supports scores up to 120 seconds.")
            case .invalidPosition: return String(localized: "Invalid playback position.")
            case .bufferAllocation: return String(localized: "Could not allocate audio buffer.")
            }
        }
    }
}
