import Foundation

// MARK: - LLMProvider Protocol

/// Protocol for LLM backends used by PageIndex
/// Implement this to integrate with your preferred LLM (OpenAI, Anthropic, local models, etc.)
public protocol LLMProvider: Sendable {
    /// Generate a response for the given prompt
    /// - Parameters:
    ///   - systemPrompt: The system/instruction prompt
    ///   - userMessage: The user's message/query
    ///   - temperature: Sampling temperature (0.0-1.0)
    /// - Returns: The generated response text
    func generate(
        systemPrompt: String,
        userMessage: String,
        temperature: Float
    ) async throws -> String

    /// Whether this provider is available for use
    var isAvailable: Bool { get }

    /// Display name of this provider
    var name: String { get }
}

// MARK: - Default Implementation

extension LLMProvider {
    public var isAvailable: Bool { true }
}

// MARK: - LLM Errors

public enum LLMError: LocalizedError {
    case providerNotAvailable
    case generationFailed(String)
    case invalidResponse
    case timeout

    public var errorDescription: String? {
        switch self {
        case .providerNotAvailable:
            return "LLM provider is not available"
        case .generationFailed(let message):
            return "Generation failed: \(message)"
        case .invalidResponse:
            return "Invalid response from LLM"
        case .timeout:
            return "LLM request timed out"
        }
    }
}

// MARK: - MockLLMProvider (for testing)

/// A mock LLM provider that returns predefined responses
/// Useful for testing without requiring an actual LLM
public final class MockLLMProvider: LLMProvider, @unchecked Sendable {
    public let name = "Mock"
    public var isAvailable: Bool = true

    /// Predefined responses keyed by pattern in user message
    public var responses: [String: String] = [:]

    /// Default response when no pattern matches
    public var defaultResponse: String = "[]"

    public init() {}

    public func generate(
        systemPrompt: String,
        userMessage: String,
        temperature: Float
    ) async throws -> String {
        // Check for matching patterns
        for (pattern, response) in responses {
            if userMessage.lowercased().contains(pattern.lowercased()) {
                return response
            }
        }
        return defaultResponse
    }

    /// Add a response for messages containing the given pattern
    public func addResponse(for pattern: String, response: String) {
        responses[pattern] = response
    }
}

// MARK: - NullLLMProvider (NLP-only mode)

/// A null LLM provider for NLP-only mode
/// Always throws, forcing fallback to NLP-based processing
public final class NullLLMProvider: LLMProvider, @unchecked Sendable {
    public let name = "None"
    public let isAvailable = false

    public init() {}

    public func generate(
        systemPrompt: String,
        userMessage: String,
        temperature: Float
    ) async throws -> String {
        throw LLMError.providerNotAvailable
    }
}
