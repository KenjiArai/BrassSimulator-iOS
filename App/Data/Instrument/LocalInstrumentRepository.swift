import Foundation
import BrassCore

struct LocalInstrumentRepository: InstrumentRepository {
    let bundle: Bundle
    init(bundle: Bundle = .main) { self.bundle = bundle }

    func list() async throws -> [InstrumentSummary] {
        let urls = bundle.urls(forResourcesWithExtension: "json", subdirectory: "Instruments") ?? []
        guard urls.isEmpty == false else { throw InstrumentError.invalid("missing instruments") }
        return try urls.map { url in
            let dto = try decode(url)
            return InstrumentSummary(id: dto.id, name: Self.displayName(dto.id))
        }.sorted { $0.name < $1.name }
    }

    func get(id: String) async throws -> Instrument {
        guard let url = bundle.url(forResource: id, withExtension: "json", subdirectory: "Instruments") else {
            throw InstrumentError.invalid("missing instrument: \(id)")
        }
        let dto = try decode(url)
        guard dto.id == id else { throw InstrumentError.invalid("instrument ID") }
        return try dto.toDomain()
    }

    private func decode(_ url: URL) throws -> InstrumentDTO {
        let dto = try JSONDecoder().decode(InstrumentDTO.self, from: Data(contentsOf: url))
        guard dto.schemaVersion == 1 else { throw InstrumentError.invalid("schema version") }
        return dto
    }

    private static func displayName(_ id: String) -> String {
        let names: [String: String] = [
            "baritone_bb": "B♭ Baritone", "cornet_bb": "B♭ Cornet",
            "euphonium_bb": "B♭ Euphonium", "flugelhorn_bb": "B♭ Flugelhorn",
            "horn_bb": "B♭ Horn", "horn_f": "F Horn", "horn_double_f_bb": "F/B♭ Double Horn",
            "tenor_horn_eb": "E♭ Tenor Horn", "trombone_bb": "B♭ Trombone", "trombone_bb_f": "B♭/F Trombone",
            "trumpet_bb": "B♭ Trumpet", "trumpet_c": "C Trumpet",
            "tuba_bb": "B♭ Tuba", "tuba_c": "C Tuba", "tuba_eb": "E♭ Tuba", "tuba_f": "F Tuba"
        ]
        return names[id] ?? id
    }

    private struct OffsetDTO: Decodable {
        let id: Int
        let semitones: Int
        var valve: Valve { Valve(id: id, semitones: semitones) }
        var position: SlidePosition { SlidePosition(id: id, semitones: semitones) }
    }

    private struct TubeDTO: Decodable {
        let id: String
        let basePitch: Int
        let triggerPressed: Bool
        let positions: [OffsetDTO]?
        var domain: Tube {
            Tube(id: id, basePitch: basePitch, triggerPressed: triggerPressed, positions: positions?.map(\.position))
        }
    }

    private struct FingeringDTO: Decodable {
        let tubeID: String?
        let valves: [Int]?
        let position: Int?
        let harmonic: Int
        let triggerPressed: Bool?
    }

    private struct OverrideDTO: Decodable {
        let pitch: Int
        let fingerings: [FingeringDTO]
    }

    private struct InstrumentDTO: Decodable {
        let schemaVersion: Int
        let id: String
        let basePitch: Int
        let transposition: Int
        let mechanism: String
        let valves: [OffsetDTO]
        let tubes: [TubeDTO]
        let positions: [OffsetDTO]?
        let fingeringOverrides: [OverrideDTO]

        func toDomain() throws -> Instrument {
            guard let mechanism = Mechanism(rawValue: mechanism),
                  let main = tubes.first(where: { $0.triggerPressed == false }) else {
                throw InstrumentError.invalid(id)
            }
            let overrides = try fingeringOverrides.map { entry in
                let fingerings = try entry.fingerings.map { f in
                    guard let tube = tubes.first(where: { $0.id == (f.tubeID ?? main.id) }) else {
                        throw InstrumentError.invalid("unknown tube")
                    }
                    return Fingering(tubeID: tube.id, valves: f.valves ?? [], position: f.position,
                                     harmonic: f.harmonic, triggerPressed: f.triggerPressed ?? tube.triggerPressed)
                }
                return FingeringOverride(pitch: entry.pitch, fingerings: fingerings)
            }
            return try Instrument(id: id, basePitch: basePitch, transposition: transposition, mechanism: mechanism,
                                  valves: valves.map(\.valve), tubes: tubes.map(\.domain),
                                  positions: positions?.map(\.position) ?? [], fingeringOverrides: overrides)
        }
    }
}
