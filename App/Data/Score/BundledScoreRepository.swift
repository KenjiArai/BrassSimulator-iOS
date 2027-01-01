import Foundation
import BrassCore

struct BundledScoreRepository: ScoreRepository {
    let bundle: Bundle

    init(bundle: Bundle = .main) { self.bundle = bundle }

    func get(id: String) async throws -> Score {
        guard let url = bundle.url(forResource: id, withExtension: "json", subdirectory: "Scores") else {
            throw ScoreError.invalid("missing score: \(id)")
        }
        let dto = try JSONDecoder().decode(ScoreDTO.self, from: Data(contentsOf: url))
        guard dto.schemaVersion == 1, dto.id == id else {
            throw ScoreError.invalid("score schema or ID")
        }
        return try Score(id: dto.id, title: dto.title, ticksPerQuarterNote: dto.ticksPerQuarterNote ?? 480,
                         tracks: dto.tracks.map { try $0.toDomain() })
    }

    private struct ScoreDTO: Decodable {
        let schemaVersion: Int
        let id: String
        let title: String
        let ticksPerQuarterNote: Int?
        let tracks: [TrackDTO]
    }

    private struct TrackDTO: Decodable {
        let id: String
        let name: String
        let channel: Int?
        let program: Int?
        let notes: [EventDTO]

        func toDomain() throws -> TrackInput {
            TrackInput(id: id, name: name, channel: channel, program: program, events: try notes.map { try $0.toDomain() })
        }
    }

    private struct EventDTO: Decodable {
        let id: String?
        let tick: Int?
        let pitch: Int?
        let duration: Int?
        let rest: Int?
        let bpm: Double?
        let velocity: Int?
        let timeSignature: [Int]?

        func toDomain() throws -> ScoreEvent {
            let count = [pitch != nil, rest != nil, bpm != nil, velocity != nil, timeSignature != nil]
                .filter { $0 }.count
            guard count == 1, (pitch != nil) == (duration != nil) else {
                throw ScoreError.invalid("ambiguous or incomplete event")
            }
            let kind: ScoreEventKind
            if let pitch, let duration {
                kind = .note(pitch: try Pitch(pitch), duration: duration)
            } else if let rest {
                kind = .rest(duration: rest)
            } else if let bpm {
                kind = .tempo(bpm)
            } else if let velocity {
                kind = .velocity(velocity)
            } else if let signature = timeSignature, signature.count == 2 {
                kind = .timeSignature(numerator: signature[0], denominator: signature[1])
            } else {
                throw ScoreError.invalid("unknown event")
            }
            return ScoreEvent(tick: tick, id: id, kind: kind)
        }
    }
}
