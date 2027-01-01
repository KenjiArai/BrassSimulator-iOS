import Foundation

public struct CreatePerformanceTimelineUseCase {
    public struct Input {
        public let score: Score
        public let instrument: Instrument
        public let trackID: String?
        public init(score: Score, instrument: Instrument, trackID: String? = nil) {
            self.score = score; self.instrument = instrument; self.trackID = trackID
        }
    }

    public init() {}

    public func execute(_ input: Input) throws -> PerformanceTimeline {
        let score = input.score
        let selectedTrack: Track?
        if let id = input.trackID {
            selectedTrack = score.tracks.first { $0.id == id }
        } else {
            selectedTrack = score.tracks.first
        }
        guard let track = selectedTrack else {
            throw ScoreError.invalid("unknown track")
        }
        guard track.notes.isEmpty == false else { throw ScoreError.invalid("no notes to play") }
        var notes: [PerformanceNote] = []
        var previousEnd = 0
        for note in track.notes {
            guard note.tick >= previousEnd else {
                throw ScoreError.unsupported("overlapping notes; initial demo is monophonic")
            }
            let start = score.seconds(at: note.tick)
            let end = score.seconds(at: note.endTick)
            guard start.isFinite, end.isFinite, end > start else { throw ScoreError.invalid("invalid note time") }
            notes.append(PerformanceNote(id: note.id, pitch: note.pitch, startTime: start,
                                         duration: end - start, velocity: note.velocity,
                                         fingeringResult: input.instrument.resolve(note.pitch)))
            previousEnd = note.endTick
        }
        let duration = score.seconds(at: track.endTick)
        guard duration.isFinite, duration > 0 else { throw ScoreError.invalid("invalid song duration") }
        let tempos = score.tempos.map { PerformanceTempo(time: score.seconds(at: $0.tick), bpm: $0.bpm) }
        return PerformanceTimeline(notes: notes, duration: duration, tempos: tempos)
    }
}
