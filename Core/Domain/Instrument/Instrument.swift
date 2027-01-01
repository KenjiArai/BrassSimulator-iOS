import Foundation

public enum InstrumentError: Error, LocalizedError {
    case invalid(String)

    public var errorDescription: String? {
        switch self { case .invalid(let reason): return "Invalid instrument: \(reason)" }
    }
}

public enum Mechanism: String, Sendable { case valve, slide }

public struct Valve: Equatable, Sendable {
    public let id: Int
    public let semitones: Int
    public init(id: Int, semitones: Int) { self.id = id; self.semitones = semitones }
}

public struct SlidePosition: Equatable, Sendable {
    public let id: Int
    public let semitones: Int
    public init(id: Int, semitones: Int) { self.id = id; self.semitones = semitones }
}

public struct Tube: Equatable, Sendable {
    public let id: String
    public let basePitch: Int
    public let triggerPressed: Bool
    public let positions: [SlidePosition]?
    public init(id: String, basePitch: Int, triggerPressed: Bool = false, positions: [SlidePosition]? = nil) {
        self.id = id; self.basePitch = basePitch; self.triggerPressed = triggerPressed; self.positions = positions
    }
}

public struct Fingering: Equatable, Sendable {
    public let tubeID: String
    public let valves: [Int]
    public let position: Int?
    public let harmonic: Int
    public let triggerPressed: Bool

    public init(tubeID: String, valves: [Int] = [], position: Int? = nil, harmonic: Int, triggerPressed: Bool = false) {
        self.tubeID = tubeID; self.valves = valves.sorted(); self.position = position
        self.harmonic = harmonic; self.triggerPressed = triggerPressed
    }

    public var isOpen: Bool {
        valves.isEmpty && (position == nil || position == 1) && triggerPressed == false
    }
}

public struct FingeringOverride: Equatable, Sendable {
    public let pitch: Int
    public let fingerings: [Fingering]
    public init(pitch: Int, fingerings: [Fingering]) { self.pitch = pitch; self.fingerings = fingerings }
}

public enum FingeringResult: Equatable, Sendable {
    case defined(Fingering)
    case theoretical(Fingering, cents: Double)
    case unresolved

    public var fingering: Fingering? {
        switch self {
        case .defined(let f), .theoretical(let f, _): return f
        case .unresolved: return nil
        }
    }

    public var isUnverified: Bool {
        if case .theoretical = self { return true }
        return false
    }
}

public struct Instrument: Identifiable, Sendable {
    public let id: String
    public let basePitch: Int
    public let transposition: Int
    public let mechanism: Mechanism
    public let valves: [Valve]
    public let tubes: [Tube]
    public let positions: [SlidePosition]
    public let fingeringOverrides: [FingeringOverride]

    public init(id: String, basePitch: Int, transposition: Int, mechanism: Mechanism,
                valves: [Valve], tubes: [Tube], positions: [SlidePosition] = [],
                fingeringOverrides: [FingeringOverride] = []) throws {
        guard id.isEmpty == false, (0...127).contains(basePitch), (-24...24).contains(transposition),
              tubes.isEmpty == false, Set(tubes.map(\.id)).count == tubes.count,
              tubes.allSatisfy({ (0...127).contains($0.basePitch) && $0.id.isEmpty == false }),
              tubes.contains(where: { $0.triggerPressed == false && $0.basePitch == basePitch }),
              valves.count <= 8, Set(valves.map(\.id)).count == valves.count,
              valves.allSatisfy({ $0.id > 0 && (-24...0).contains($0.semitones) }),
              Self.validPositions(positions),
              tubes.allSatisfy({ Self.validPositions($0.positions ?? positions) }) else {
            throw InstrumentError.invalid(id)
        }
        switch mechanism {
        case .valve:
            guard valves.isEmpty == false else { throw InstrumentError.invalid("missing valves") }
        case .slide:
            guard positions.isEmpty == false, valves.isEmpty else { throw InstrumentError.invalid("slide") }
        }
        guard Set(fingeringOverrides.map(\.pitch)).count == fingeringOverrides.count,
              fingeringOverrides.allSatisfy({ (0...127).contains($0.pitch) && $0.fingerings.isEmpty == false }) else {
            throw InstrumentError.invalid("fingering overrides")
        }
        self.id = id; self.basePitch = basePitch; self.transposition = transposition; self.mechanism = mechanism
        self.valves = valves.sorted { $0.id < $1.id }; self.tubes = tubes
        self.positions = positions.sorted { $0.id < $1.id }; self.fingeringOverrides = fingeringOverrides
        for entry in fingeringOverrides {
            for f in entry.fingerings {
                guard let calculated = nominalPitch(for: f),
                      abs(calculated - Double(entry.pitch)) <= 0.5 else {
                    throw InstrumentError.invalid("override pitch \(entry.pitch)")
                }
            }
        }
    }

    private static func validPositions(_ positions: [SlidePosition]) -> Bool {
        Set(positions.map(\.id)).count == positions.count &&
        positions.allSatisfy { $0.id > 0 && (-24...0).contains($0.semitones) }
    }

    public func writtenPitch(for pitch: Pitch) -> Int { pitch.midi - transposition }

    public func nominalPitch(for fingering: Fingering) -> Double? {
        guard fingering.harmonic > 0,
              let tube = tubes.first(where: { $0.id == fingering.tubeID }),
              tube.triggerPressed == fingering.triggerPressed else { return nil }
        let shift: Int
        switch mechanism {
        case .valve:
            guard fingering.position == nil, Set(fingering.valves).count == fingering.valves.count,
                  fingering.valves.allSatisfy({ id in valves.contains { $0.id == id } }) else { return nil }
            shift = valves.filter { fingering.valves.contains($0.id) }.reduce(0) { $0 + $1.semitones }
        case .slide:
            guard fingering.valves.isEmpty,
                  let position = (tube.positions ?? positions).first(where: { $0.id == fingering.position }) else {
                return nil
            }
            shift = position.semitones
        }
        return Double(tube.basePitch + shift) + 12 * log2(Double(fingering.harmonic))
    }

    public func resolve(_ pitch: Pitch) -> FingeringResult {
        if let defined = fingeringOverrides.first(where: { $0.pitch == pitch.midi })?.fingerings.first {
            return .defined(defined)
        }
        var candidates: [(f: Fingering, cents: Double)] = []
        for tube in tubes {
            switch mechanism {
            case .valve:
                for mask in 0..<(1 << valves.count) {
                    let selected = valves.enumerated().filter { mask & (1 << $0.offset) != 0 }.map(\.element)
                    let base = tube.basePitch + selected.reduce(0) { $0 + $1.semitones }
                    for h in Self.nearestHarmonics(base: base, pitch: pitch.midi) {
                        let f = Fingering(tubeID: tube.id, valves: selected.map(\.id), harmonic: h, triggerPressed: tube.triggerPressed)
                        append(f, target: pitch, to: &candidates)
                    }
                }
            case .slide:
                for position in tube.positions ?? positions {
                    for h in Self.nearestHarmonics(base: tube.basePitch + position.semitones, pitch: pitch.midi) {
                        let f = Fingering(tubeID: tube.id, position: position.id, harmonic: h, triggerPressed: tube.triggerPressed)
                        append(f, target: pitch, to: &candidates)
                    }
                }
            }
        }
        // Deterministic provisional priority: pitch error, then fewer controls, lower partial, tube/order.
        let sorted = candidates.enumerated().sorted { a, b in
            let x = a.element, y = b.element
            let dx = abs(x.cents), dy = abs(y.cents)
            if abs(dx - dy) > 0.0001 { return dx < dy }
            let cx = x.f.valves.count + (x.f.triggerPressed ? 1 : 0)
            let cy = y.f.valves.count + (y.f.triggerPressed ? 1 : 0)
            if cx != cy { return cx < cy }
            if x.f.harmonic != y.f.harmonic { return x.f.harmonic < y.f.harmonic }
            return a.offset < b.offset
        }
        guard let best = sorted.first?.element else { return .unresolved }
        return .theoretical(best.f, cents: best.cents)
    }

    private static func nearestHarmonics(base: Int, pitch: Int) -> [Int] {
        let ideal = pow(2, Double(pitch - base) / 12)
        guard ideal.isFinite, ideal <= Double(Int32.max) else { return [] }
        let lower = max(1, Int(floor(ideal)))
        let upper = max(1, Int(ceil(ideal)))
        return lower == upper ? [lower] : [lower, upper]
    }

    private func append(_ fingering: Fingering, target: Pitch, to candidates: inout [(f: Fingering, cents: Double)]) {
        guard let calculated = nominalPitch(for: fingering) else { return }
        let cents = (calculated - Double(target.midi)) * 100
        if abs(cents) <= 50 {
            candidates.append((fingering, cents))
        }
    }
}
