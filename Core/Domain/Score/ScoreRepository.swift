public protocol ScoreRepository {
    func get(id: String) async throws -> Score
}
