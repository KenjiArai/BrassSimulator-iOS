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

    @discardableResult
    func viewDidAppear() -> Task<Void, Never>? {
        guard state.timeline == nil, state.isLoading == false else { return nil }
        return prepare(instrumentID: state.selectedID)
    }

    func selectedInstrument(_ id: String) {
        guard id != state.selectedID else { return }
        tappedStop()
        prepare(instrumentID: id)
    }

    func tappedPlay() {
        guard state.isLoading == false, state.status != .playing, let timeline = state.timeline else { return }
        observationTask?.cancel()
        observationTask = nil
        let start = state.status == .paused ? state.position : 0
        do {
            let session = try startPlayback.execute(.init(timeline: timeline, position: start))
            apply(session.initialSnapshot)
            observationTask = Task { @MainActor [weak self] in
                defer {
                    if Task.isCancelled == false { self?.observationTask = nil }
                }
                for await event in session.events {
                    guard Task.isCancelled == false, let self else { return }
                    self.apply(event)
                }
            }
        } catch {
            let message = error.localizedDescription
            var failedState = state
            failedState.error = message
            failedState.status = .failed(message)
            state = failedState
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
        loadingTask = nil
        loadID = UUID()
        state.isLoading = false
        tappedStop()
    }

    func tappedRetry() { prepare(instrumentID: state.selectedID) }

    @discardableResult
    private func prepare(instrumentID: String) -> Task<Void, Never> {
        loadingTask?.cancel()
        let token = UUID()
        loadID = token

        var loadingState = state
        loadingState.selectedID = instrumentID
        loadingState.isLoading = true
        loadingState.error = nil
        loadingState.timeline = nil
        loadingState.instrument = nil
        state = loadingState

        let task = Task { @MainActor [weak self] in
            guard let self else { return }
            defer {
                if loadID == token { loadingTask = nil }
            }
            do {
                try Task.checkCancellation()
                let instruments = try await listInstruments.execute()
                try Task.checkCancellation()
                let score = try await getScore.execute("sample_001")
                try Task.checkCancellation()
                let instrument = try await getInstrument.execute(instrumentID)
                try Task.checkCancellation()
                let timeline = try createTimeline.execute(.init(score: score, instrument: instrument))
                try Task.checkCancellation()
                guard loadID == token else { return }

                var readyState = state
                readyState.instruments = instruments
                readyState.scoreTitle = score.title
                readyState.instrument = instrument
                readyState.timeline = timeline
                readyState.status = .stopped
                readyState.position = 0
                readyState.isLoading = false
                state = readyState
            } catch {
                guard loadID == token else { return }

                var endedState = state
                endedState.isLoading = false
                if Task.isCancelled == false, (error is CancellationError) == false {
                    endedState.error = error.localizedDescription
                }
                state = endedState
            }
        }
        loadingTask = task
        return task
    }

    private func apply(_ snapshot: PlaybackSnapshot) {
        var nextState = state
        nextState.position = snapshot.position
        nextState.status = snapshot.status
        switch snapshot.status {
        case .playing:
            nextState.error = nil
        case .failed(let message):
            nextState.error = message
        default:
            break
        }
        state = nextState
    }
}
