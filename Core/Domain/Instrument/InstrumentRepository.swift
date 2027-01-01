public struct InstrumentSummary: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public init(id: String, name: String) { self.id = id; self.name = name }
}

public protocol InstrumentRepository {
    func list() async throws -> [InstrumentSummary]
    func get(id: String) async throws -> Instrument
}
