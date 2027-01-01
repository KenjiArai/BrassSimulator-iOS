import Foundation

public enum PlaybackStatus: Equatable, Sendable {
    case stopped, playing, paused, finished, failed(String)
}

public struct PlaybackSnapshot: Equatable, Sendable {
    public let sessionID: UUID
    public let position: TimeInterval
    public let status: PlaybackStatus
    public init(sessionID: UUID, position: TimeInterval, status: PlaybackStatus) {
        self.sessionID = sessionID; self.position = position; self.status = status
    }
}

public struct PlaybackSession: Sendable {
    public let initialSnapshot: PlaybackSnapshot
    public let events: AsyncStream<PlaybackSnapshot>
    public init(initialSnapshot: PlaybackSnapshot, events: AsyncStream<PlaybackSnapshot>) {
        self.initialSnapshot = initialSnapshot; self.events = events
    }
}

@MainActor
public protocol PlaybackService: AnyObject {
    func start(timeline: PerformanceTimeline, position: TimeInterval) throws -> PlaybackSession
    func pause() -> PlaybackSnapshot
    func stop() -> PlaybackSnapshot
}
