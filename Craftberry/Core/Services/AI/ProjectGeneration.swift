import Foundation

public enum ProjectGenerationOutcome: String, Codable, Sendable {
    case ready
    case unsupported
}

public struct ProjectGeneration: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let outcome: ProjectGenerationOutcome
    public let message: String
    public let project: AddOnProject?
    /// The server's craft allowance when it answered. Nil for local clients and cached results.
    public let allowance: GenerationAllowance?
    /// The server's refund key for this generation. Nil when nothing was charged.
    public let generationID: String?

    public init(
        schemaVersion: Int = 1,
        outcome: ProjectGenerationOutcome,
        message: String,
        project: AddOnProject?,
        allowance: GenerationAllowance? = nil,
        generationID: String? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.outcome = outcome
        self.message = message
        self.project = project
        self.allowance = allowance
        self.generationID = generationID
    }

    func attaching(allowance: GenerationAllowance?, generationID: String?) -> ProjectGeneration {
        ProjectGeneration(
            schemaVersion: schemaVersion,
            outcome: outcome,
            message: message,
            project: project,
            allowance: allowance,
            generationID: generationID
        )
    }
}

public protocol LLMClient: Sendable {
    func generateProject(from prompt: String) async throws -> ProjectGeneration
}

public enum LLMClientError: LocalizedError {
    case missingAPIKey
    case invalidResponse
    case requestFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey: "Add an OpenAI API key to the local Debug configuration before generating."
        case .invalidResponse: "The AI returned an unusable result. Please try again."
        case .requestFailed(let message): message
        }
    }
}
