import Foundation

public struct GenerationAllowance: Codable, Equatable, Sendable {
    public let freeCraftsRemaining: Int
    public let isPro: Bool

    public init(freeCraftsRemaining: Int, isPro: Bool) {
        self.freeCraftsRemaining = freeCraftsRemaining
        self.isPro = isPro
    }
}

public struct BackendEntitlementClient: Sendable {
    private let baseURL: URL
    private let credentialProvider: any RuntimeGenerationCredentialProvider
    private let session: URLSession

    public init(baseURL: URL, credentialProvider: any RuntimeGenerationCredentialProvider, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.credentialProvider = credentialProvider
        self.session = session
    }

    public func synchronize(signedTransaction: String) async throws -> GenerationAllowance {
        guard baseURL.scheme == "https", baseURL.host != nil, baseURL.query == nil, baseURL.fragment == nil else {
            throw BackendGenerationClientError.invalidEndpoint
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let body = try encoder.encode(["signedTransaction": signedTransaction])
        let operationKey = UUID().uuidString.lowercased()
        var repairedSession = false
        for attempt in 0..<4 {
            do {
                let credentials = try await credentialProvider.requestCredentials(
                    for: body, idempotencyKey: operationKey, path: "/v1/entitlement"
                )
                guard !credentials.bearerToken.isEmpty else { throw BackendGenerationClientError.missingCredential }
                var request = URLRequest(url: baseURL.appending(path: "v1/entitlement"))
                request.httpMethod = "POST"
                request.httpBody = body
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.setValue("Bearer \(credentials.bearerToken)", forHTTPHeaderField: "Authorization")
                request.setValue(operationKey, forHTTPHeaderField: "Idempotency-Key")
                request.setValue(credentials.assertionHeaders.challengeID, forHTTPHeaderField: "App-Attest-Challenge-ID")
                request.setValue(credentials.assertionHeaders.clientData, forHTTPHeaderField: "App-Attest-Client-Data")
                request.setValue(credentials.assertionHeaders.assertion, forHTTPHeaderField: "App-Attest-Assertion")
                let (data, response) = try await session.data(for: request)
                guard let response = response as? HTTPURLResponse else { throw BackendGenerationClientError.invalidResponse }
                let code = (try? JSONDecoder().decode(ServiceError.self, from: data))?.error
                if response.statusCode == 401, code == "unknown_session", !repairedSession {
                    repairedSession = try await credentialProvider.invalidateSession(ifBearerToken: credentials.bearerToken)
                    if repairedSession { continue }
                }
                if response.statusCode == 409, code == "assertion_counter_out_of_order", attempt < 3 { continue }
                if response.statusCode >= 500 { throw BackendGenerationClientError.serviceUnavailable }
                guard (200..<300).contains(response.statusCode) else {
                    throw BackendGenerationClientError.requestFailed(statusCode: response.statusCode)
                }
                return try JSONDecoder().decode(GenerationAllowance.self, from: data)
            } catch BackendGenerationClientError.appAttestKeyInvalid where attempt < 3 {
                continue
            }
        }
        throw BackendGenerationClientError.serviceUnavailable
    }
}

private struct ServiceError: Decodable {
    let error: String
}
