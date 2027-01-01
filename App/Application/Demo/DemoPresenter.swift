import SwiftUI
import BrassCore

struct DemoViewState {
    var instruments: [InstrumentSummary] = []
    var selectedID = "trumpet_bb"
    var scoreTitle = ""
    var instrument: Instrument?
    var timeline: PerformanceTimeline?
    var position: TimeInterval = 0
    var status: PlaybackStatus = .stopped
    var isLoading = false
    var error: String?
}

@MainActor
final class DemoPresenter: ObservableObject {
    @Published private(set) var state = DemoViewState()
    private let getScore: GetScoreUseCase
    private let getInstrument: GetInstrumentUseCase
    private let listInstruments: ListInstrumentsUseCase
    private let createTimeline: CreatePerformanceTimelineUseCase
    private let startPlayback: StartPlaybackUseCase
    private let pausePlayback: PausePlaybackUseCase
    private let stopPlayback: StopPlaybackUseCase
    private var loadingTask: Task<Void, Never>?
    private var observationTask: Task<Void, Never>?
    private var loadID = UUID()

    init(getScore: GetScoreUseCase, getInstrument: GetInstrumentUseCase,
         listInstruments: ListInstrumentsUseCase, createTimeline: CreatePerformanceTimelineUseCase,
         startPlayback: StartPlaybackUseCase, pausePlayback: PausePlaybackUseCase,
         stopPlayback: StopPlaybackUseCase) {
        self.getScore = getScore
        self.getInstrument = getInstrument
        self.listInstruments = listInstruments
        self.createTimeline = createTimeline
        self.startPlayback = startPlayback
        self.pausePlayback = pausePlayback
        self.stopPlayback = stopPlayback
    }

    func viewDidAppear() {
        if state.timeline == nil { prepare() }
    }

    func selectedInstrument(_ id: String) {
        guard id != state.selectedID else { return }
        tappedStop()
        state.selectedID = id
        prepare()
    }

    func tappedPlay() {
        guard state.isLoading == false, state.status != .playing, let timeline = state.timeline else { return }
        observationTask?.cancel()
        state.error = nil
        let start = state.status == .paused ? state.position : 0
        do {
            let session = try startPlayback.execute(.init(timeline: timeline, position: start))
            apply(session.initialSnapshot)
            observationTask = Task { @MainActor [weak self] in
                for await event in session.events {
                    guard Task.isCancelled == false, let self else { return }
                    self.apply(event)
                }
            }
        } catch {
            state.error = error.localizedDescription
            state.status = .failed(error.localizedDescription)
        }
    }

    func tappedPause() {
        guard state.status == .playing else { return }
        observationTask?.cancel()
        observationTask = nil
        apply(pausePlayback.execute())
    }

    func tappedStop() {
        observationTask?.cancel()
        observationTask = nil
        apply(stopPlayback.execute())
    }

    func interrupted() { tappedPause() }

    func viewDidDisappear() {
        loadingTask?.cancel()
        loadID = UUID()
        state.isLoading = false
        tappedStop()
    }

    func tappedRetry() { prepare() }

    private func prepare() {
        loadingTask?.cancel()
        let token = UUID()
        loadID = token
        let id = state.selectedID
        state.isLoading = true
        state.error = nil
        state.timeline = nil
        state.instrument = nil
        loadingTask = Task { @MainActor [weak self] in
            guard let self else { return }
            do {
                let instruments = try await listInstruments.execute()
                let score = try await getScore.execute("sample_001")
                let instrument = try await getInstrument.execute(id)
                let timeline = try createTimeline.execute(.init(score: score, instrument: instrument))
                guard Task.isCancelled == false, loadID == token else { return }
                state.instruments = instruments
                state.scoreTitle = score.title
                state.instrument = instrument
                state.timeline = timeline
                state.status = .stopped
                state.position = 0
                state.isLoading = false
            } catch {
                guard Task.isCancelled == false, loadID == token else { return }
                state.error = error.localizedDescription
                state.isLoading = false
            }
        }
    }

    private func apply(_ snapshot: PlaybackSnapshot) {
        state.position = snapshot.position
        state.status = snapshot.status
        if case .failed(let message) = snapshot.status { state.error = message }
    }
}
