public struct GetInstrumentUseCase {
    private let repository: any InstrumentRepository
    public init(repository: any InstrumentRepository) { self.repository = repository }
    public func execute(_ id: String) async throws -> Instrument { try await repository.get(id: id) }
}

public struct ListInstrumentsUseCase {
    private let repository: any InstrumentRepository
    public init(repository: any InstrumentRepository) { self.repository = repository }
    public func execute() async throws -> [InstrumentSummary] { try await repository.list() }
}
