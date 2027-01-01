import Foundation

@MainActor
public struct PausePlaybackUseCase {

    private let service: any PlaybackService
    public init(service: any PlaybackService) { self.service = service }
    public func execute() -> PlaybackSnapshot { service.pause() }
}
