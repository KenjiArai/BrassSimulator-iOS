import XCTest
@testable import BrassCore

final class BrassCoreTests: XCTestCase {
    private func note(_ pitch: Int, _ duration: Int, tick: Int? = nil) throws -> ScoreEvent {
        ScoreEvent(tick: tick, kind: .note(pitch: try Pitch(pitch), duration: duration))
    }

    private func score(_ events: [ScoreEvent]) throws -> Score {
        try Score(id: "test", title: "Test", tracks: [.init(id: "main", name: "Main", events: events)])
    }

    private func trumpet() throws -> Instrument {
        let open = Fingering(tubeID: "main", harmonic: 2)
        return try Instrument(id: "trumpet", basePitch: 46, transposition: -2, mechanism: .valve,
                              valves: [.init(id: 1, semitones: -2), .init(id: 2, semitones: -1), .init(id: 3, semitones: -3)],
                              tubes: [.init(id: "main", basePitch: 46)],
                              fingeringOverrides: [.init(pitch: 58, fingerings: [open])])
    }

    func testSequentialEventsAndTempoChanges() throws {
        let score = try score([
            .init(kind: .tempo(120)), .init(kind: .velocity(80)),
            note(58, 480), note(60, 480), note(62, 240), note(63, 240),
            .init(kind: .tempo(90)), .init(kind: .rest(duration: 480)),
            .init(kind: .velocity(95)), note(65, 960),
            .init(kind: .tempo(140)), note(67, 480)
        ])
        let timeline = try CreatePerformanceTimelineUseCase().execute(.init(score: score, instrument: trumpet()))
        XCTAssertEqual(timeline.notes.map(\.pitch.midi), [58, 60, 62, 63, 65, 67])
        XCTAssertEqual(score.tracks[0].notes.map(\.tick), [0, 480, 960, 1200, 1920, 2880])
        XCTAssertEqual(timeline.notes[4].startTime, 1.5 + 60.0 / 90, accuracy: 0.000001)
        XCTAssertEqual(timeline.notes[4].duration, 120.0 / 90, accuracy: 0.000001)
        XCTAssertEqual(timeline.duration, 3.5 + 60.0 / 140, accuracy: 0.000001)
        XCTAssertEqual(timeline.notes[4].velocity, 95)
        XCTAssertNil(timeline.activeNote(at: 1.7))
        XCTAssertEqual(timeline.bpm(at: 1.5), 90)
        XCTAssertEqual(timeline.bpm(at: 3.5), 140)
        XCTAssertEqual(timeline.activeNote(at: 0.5)?.pitch.midi, 60)
        XCTAssertNil(timeline.activeNote(at: timeline.duration))
    }

    func testTempoInsideSustainedNote() throws {
        let score = try score([
            .init(kind: .tempo(120)), note(58, 960), .init(tick: 480, kind: .tempo(60)), note(60, 480)
        ])
        let timeline = try CreatePerformanceTimelineUseCase().execute(.init(score: score, instrument: trumpet()))
        XCTAssertEqual(timeline.notes[0].duration, 1.5, accuracy: 0.000001)
        XCTAssertEqual(timeline.notes[1].startTime, 1.5, accuracy: 0.000001)
        XCTAssertEqual(timeline.duration, 2.5, accuracy: 0.000001)
    }

    func testDefinedOpenAndWrittenPitch() throws {
        let instrument = try trumpet()
        let pitch = try Pitch(58)
        guard case .defined(let fingering) = instrument.resolve(pitch) else { return XCTFail("Expected override") }
        XCTAssertTrue(fingering.isOpen)
        XCTAssertEqual(fingering.valves, [])
        XCTAssertEqual(instrument.writtenPitch(for: pitch), 60)
    }

    func testTheoreticalAndUnresolvedAreBothKept() throws {
        let instrument = try trumpet()
        guard case .theoretical(let f, _) = instrument.resolve(try Pitch(57)) else {
            return XCTFail("Expected theoretical fingering")
        }
        XCTAssertEqual(f.valves, [2])
        XCTAssertEqual(instrument.resolve(try Pitch(0)), .unresolved)
        let score = try score([note(0, 480), note(127, 480)])
        let timeline = try CreatePerformanceTimelineUseCase().execute(.init(score: score, instrument: instrument))
        XCTAssertEqual(timeline.notes.count, 2)
        XCTAssertEqual(timeline.notes[0].fingeringResult, .unresolved)
        // No instrument-range filter; MIDI range only.
        XCTAssertEqual(timeline.notes[1].pitch.midi, 127)
    }

    func testSlideAndTrigger() throws {
        let positions = [SlidePosition(id: 1, semitones: 0), .init(id: 2, semitones: -1)]
        let instrument = try Instrument(id: "slide", basePitch: 34, transposition: 0, mechanism: .slide,
                                        valves: [], tubes: [.init(id: "main", basePitch: 34),
                                        .init(id: "f", basePitch: 29, triggerPressed: true, positions: positions)],
                                        positions: positions)
        let fingering = instrument.resolve(try Pitch(29)).fingering
        XCTAssertEqual(fingering?.tubeID, "f")
        XCTAssertEqual(fingering?.position, 1)
        XCTAssertEqual(fingering?.triggerPressed, true)
        XCTAssertEqual(fingering?.isOpen, false)
    }

    func testInvalidDataAndOverlappingNotes() throws {
        XCTAssertThrowsError(try score([.init(kind: .tempo(0))]))
        XCTAssertThrowsError(try score([note(58, 0)]))
        XCTAssertThrowsError(try Pitch(128))
        let overlapping = try score([note(58, 960), note(60, 480, tick: 480)])
        XCTAssertThrowsError(try CreatePerformanceTimelineUseCase().execute(.init(score: overlapping, instrument: trumpet())))
        XCTAssertThrowsError(try CreatePerformanceTimelineUseCase().execute(.init(score: overlapping, instrument: trumpet(), trackID: "missing")))
    }

    func testSameTickVelocityChangesApplyBeforeNote() throws {
        let score = try score([note(58, 480), .init(tick: 0, kind: .velocity(100))])
        XCTAssertEqual(score.tracks[0].notes.first?.velocity, 100)
        XCTAssertThrowsError(try self.score([.init(kind: .velocity(90)), .init(kind: .velocity(91)), note(58, 480)]))
    }

    func testInitialDefaultsAndTrailingRest() throws {
        let score = try score([note(58, 480), .init(kind: .rest(duration: 480))])
        let timeline = try CreatePerformanceTimelineUseCase().execute(.init(score: score, instrument: trumpet()))
        XCTAssertEqual(timeline.duration, 1, accuracy: 0.000001)
        XCTAssertEqual(timeline.bpm(at: 0), 120)
        XCTAssertEqual(timeline.notes[0].velocity, 80)
        XCTAssertNil(timeline.activeNote(at: 0.75))
    }
}
