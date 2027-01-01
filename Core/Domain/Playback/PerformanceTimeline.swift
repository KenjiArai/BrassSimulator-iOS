import Foundation

public struct PerformanceNote: Identifiable, Equatable, Sendable {
    public let id: String
    public let pitch: Pitch
    public let startTime: TimeInterval
    public let duration: TimeInterval
    public let velocity: Int
    public let fingeringResult: FingeringResult

    public var endTime: TimeInterval { startTime + duration }
}

public struct PerformanceTempo: Equatable, Sendable {
    public let time: TimeInterval
    public let bpm: Double
}

public struct PerformanceTimeline: Sendable {
    public let notes: [PerformanceNote]
    public let duration: TimeInterval
    public let tempos: [PerformanceTempo]

    public func activeNote(at time: TimeInterval) -> PerformanceNote? {
        // Demo is monophonic; no independent source of time.
        notes.first { $0.startTime <= time && time < $0.endTime }
    }

    public func bpm(at time: TimeInterval) -> Double {
        tempos.last(where: { $0.time <= time })?.bpm ?? 120
    }
}
