import Foundation

@MainActor
public struct StartPlaybackUseCase {
    public struct Input {
        public let timeline: PerformanceTimeline
        public let position: TimeInterval
        public init(timeline: PerformanceTimeline, position: TimeInterval) { self.timeline = timeline; self.position = position }
    }
    private let service: any PlaybackService
    public init(service: any PlaybackService) { self.service = service }
    public func execute(_ input: Input) throws -> PlaybackSession { try service.start(timeline: input.timeline, position: input.position) }
}
