public struct GetScoreUseCase {
    private let repository: any ScoreRepository

    public init(repository: any ScoreRepository) {
        self.repository = repository
    }

    public func execute(_ id: String) async throws -> Score {
        try await repository.get(id: id)
    }
}
