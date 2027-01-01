import Foundation

public enum ScoreError: Error, Equatable, LocalizedError {
    case invalid(String)
    case unsupported(String)

    public var errorDescription: String? {
        switch self {
        case .invalid(let reason): return "Invalid score: \(reason)"
        case .unsupported(let reason): return "Unsupported score: \(reason)"
        }
    }
}

public struct Pitch: Equatable, Sendable {
    public let midi: Int

    public init(_ midi: Int) throws {
        guard (0...127).contains(midi) else { throw ScoreError.invalid("MIDI pitch \(midi)") }
        self.midi = midi
    }

    public var frequency: Double { 440 * pow(2, Double(midi - 69) / 12) }

    public static func name(of midi: Int) -> String {
        let names = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
        let pitchClass = (midi % 12 + 12) % 12
        return "\(names[pitchClass])\((midi - pitchClass) / 12 - 1)"
    }
}

public enum ScoreEventKind: Equatable, Sendable {
    case note(pitch: Pitch, duration: Int)
    case rest(duration: Int)
    case tempo(Double)
    case velocity(Int)
    case timeSignature(numerator: Int, denominator: Int)
}

public struct ScoreEvent: Equatable, Sendable {
    public let tick: Int?
    public let id: String?
    public let kind: ScoreEventKind

    public init(tick: Int? = nil, id: String? = nil, kind: ScoreEventKind) {
        self.tick = tick
        self.id = id
        self.kind = kind
    }
}

public struct TrackInput: Sendable {
    public let id: String
    public let name: String
    public let events: [ScoreEvent]
    public let channel: Int?
    public let program: Int?

    public init(id: String, name: String, channel: Int? = nil, program: Int? = nil, events: [ScoreEvent]) {
        self.id = id
        self.name = name
        self.channel = channel
        self.program = program
        self.events = events
    }
}

public struct Note: Identifiable, Equatable, Sendable {
    public let id: String
    public let pitch: Pitch
    public let tick: Int
    public let duration: Int
    public let velocity: Int

    public var endTick: Int { tick + duration }
}

public struct Track: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let notes: [Note]
    public let endTick: Int
    public let channel: Int?
    public let program: Int?
    public let events: [ScoreEvent] // preserves source events; normalization preserves the score.
}

public struct TempoChange: Equatable, Sendable {
    public let tick: Int
    public let bpm: Double
}

public struct TimeSignatureChange: Equatable, Sendable {
    public let tick: Int
    public let numerator: Int
    public let denominator: Int
}

public struct Score: Sendable {
    public let id: String
    public let title: String
    public let ticksPerQuarterNote: Int
    public let tracks: [Track]
    public let tempos: [TempoChange]
    public let timeSignatures: [TimeSignatureChange]

    public init(id: String, title: String, ticksPerQuarterNote: Int = 480, tracks: [TrackInput]) throws {
        guard id.isEmpty == false, title.isEmpty == false,
              (1...32767).contains(ticksPerQuarterNote),
              tracks.isEmpty == false, Set(tracks.map(\.id)).count == tracks.count else {
            throw ScoreError.invalid("score metadata")
        }
        self.id = id
        self.title = title
        self.ticksPerQuarterNote = ticksPerQuarterNote

        var tempoValues: [Int: Double] = [:]
        var signatures: [Int: TimeSignatureChange] = [:]
        var normalized: [Track] = []
        for (index, track) in tracks.enumerated() {
            guard track.id.isEmpty == false, track.name.isEmpty == false,
                  track.channel.map({ (0...15).contains($0) }) ?? true,
                  track.program.map({ (0...127).contains($0) }) ?? true else {
                throw ScoreError.invalid("track metadata")
            }
            var cursor = 0
            var previousTick = 0
            var velocities: [Int: Int] = [:]
            var notes: [Note] = []
            var noteIDs = Set<String>()
            for (eventIndex, event) in track.events.enumerated() {
                let tick = event.tick ?? cursor
                guard tick >= previousTick else { throw ScoreError.invalid("events must be in tick order") }
                previousTick = tick
                cursor = max(cursor, tick)
                switch event.kind {
                case .tempo(let bpm):
                    guard index == 0 else { throw ScoreError.invalid("tempo belongs to first track") }
                    guard bpm.isFinite, bpm > 0 else { throw ScoreError.invalid("BPM") }
                    if let existing = tempoValues[tick], existing != bpm {
                        throw ScoreError.invalid("conflicting tempo changes")
                    }
                    tempoValues[tick] = bpm
                case .velocity(let value):
                    guard (1...127).contains(value) else { throw ScoreError.invalid("velocity") }
                    if let existing = velocities[tick], existing != value {
                        throw ScoreError.invalid("conflicting velocity changes")
                    }
                    velocities[tick] = value
                case .timeSignature(let numerator, let denominator):
                    guard index == 0, numerator > 0, denominator > 0,
                          denominator.nonzeroBitCount == 1 else { throw ScoreError.invalid("time signature") }
                    let signature = TimeSignatureChange(tick: tick, numerator: numerator, denominator: denominator)
                    if let existing = signatures[tick], existing != signature {
                        throw ScoreError.invalid("conflicting time signatures")
                    }
                    signatures[tick] = signature
                case .note(let pitch, let duration):
                    let end = try Self.endTick(start: tick, duration: duration)
                    let noteID = event.id ?? "\(track.id):\(eventIndex)"
                    guard noteID.isEmpty == false, noteIDs.insert(noteID).inserted else {
                        throw ScoreError.invalid("duplicate or empty note id")
                    }
                    notes.append(Note(id: noteID, pitch: pitch, tick: tick, duration: duration, velocity: 80))
                    cursor = max(cursor, end)
                case .rest(let duration):
                    cursor = max(cursor, try Self.endTick(start: tick, duration: duration))
                }
            }
            // State changes at the same tick apply before the note, regardless of event order.
            let changes = velocities.sorted { $0.key < $1.key }
            var next = 0
            var velocity = 80
            let resolvedNotes = notes.map { note in
                while next < changes.count, changes[next].key <= note.tick {
                    velocity = changes[next].value
                    next += 1
                }
                return Note(id: note.id, pitch: note.pitch, tick: note.tick, duration: note.duration, velocity: velocity)
            }
            normalized.append(Track(id: track.id, name: track.name, notes: resolvedNotes, endTick: cursor,
                                    channel: track.channel, program: track.program, events: track.events))
        }
        if tempoValues[0] == nil { tempoValues[0] = 120 }
        if signatures[0] == nil { signatures[0] = TimeSignatureChange(tick: 0, numerator: 4, denominator: 4) }
        self.tracks = normalized
        self.tempos = tempoValues.map { TempoChange(tick: $0.key, bpm: $0.value) }.sorted { $0.tick < $1.tick }
        self.timeSignatures = signatures.values.sorted { $0.tick < $1.tick }
    }

    private static func endTick(start: Int, duration: Int) throws -> Int {
        guard duration > 0 else { throw ScoreError.invalid("duration must be positive") }
        let (result, overflow) = start.addingReportingOverflow(duration)
        guard overflow == false else { throw ScoreError.invalid("tick overflow") }
        return result
    }

    public func seconds(at tick: Int) -> Double {
        let target = max(0, tick)
        var seconds = 0.0
        var previous = 0
        var bpm = tempos.first?.bpm ?? 120
        for change in tempos where change.tick <= target {
            seconds += Double(change.tick - previous) / Double(ticksPerQuarterNote) * 60 / bpm
            previous = change.tick
            bpm = change.bpm
        }
        return seconds + Double(target - previous) / Double(ticksPerQuarterNote) * 60 / bpm
    }
}
