import BrassCore

@MainActor
enum DemoAssembler {
    static func assemble() -> DemoPresenter {
        let instruments = LocalInstrumentRepository()
        let scores = BundledScoreRepository()
        let audio = AudioPlaybackService()
        return DemoPresenter(
            getScore: GetScoreUseCase(repository: scores),
            getInstrument: GetInstrumentUseCase(repository: instruments),
            listInstruments: ListInstrumentsUseCase(repository: instruments),
            createTimeline: CreatePerformanceTimelineUseCase(),
            startPlayback: StartPlaybackUseCase(service: audio),
            pausePlayback: PausePlaybackUseCase(service: audio),
            stopPlayback: StopPlaybackUseCase(service: audio)
        )
    }
}
