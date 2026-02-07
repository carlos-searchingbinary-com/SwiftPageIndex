import Foundation

// MARK: - TreeSearcher

/// LLM-based tree traversal for finding relevant content
/// Uses reasoning instead of vector similarity
public final class TreeSearcher: @unchecked Sendable {

    // MARK: - Configuration

    public struct Config: Sendable {
        /// Maximum nodes to return
        public var maxResults: Int = 5

        /// Minimum relevance score (0.0-1.0)
        public var minRelevance: Float = 0.3

        /// Whether to generate answers from content
        public var generateAnswers: Bool = true

        public init() {}
    }

    // MARK: - Properties

    private let config: Config
    private let llmProvider: LLMProvider?

    // MARK: - Initialization

    public init(config: Config = Config(), llmProvider: LLMProvider? = nil) {
        self.config = config
        self.llmProvider = llmProvider
    }

    // MARK: - Search

    /// Search the tree for relevant content
    public func search(query: String, in tree: PageTree) async throws -> SearchResults {
        let startTime = Date()

        print("🔍 TreeSearcher: Searching for '\(query)' in tree with \(tree.nodeCount) nodes")

        var results: [SearchResult] = []
        var usedLLM = false

        if let provider = llmProvider, provider.isAvailable {
            // LLM-based search
            results = try await searchWithLLM(query: query, tree: tree, provider: provider)
            usedLLM = true
        } else {
            // Fallback to keyword search
            results = searchWithKeywords(query: query, tree: tree)
        }

        let elapsed = Date().timeIntervalSince(startTime)

        return SearchResults(
            query: query,
            results: Array(results.prefix(config.maxResults)),
            searchTime: elapsed,
            usedLLM: usedLLM
        )
    }

    // MARK: - LLM Search

    private func searchWithLLM(
        query: String,
        tree: PageTree,
        provider: LLMProvider
    ) async throws -> [SearchResult] {
        let treeContext = tree.toCompactString()

        let systemPrompt = """
        You are a document navigation expert. Given a tree structure,
        identify which sections are most relevant to answer a query.
        Use REASONING to determine relevance, not just keyword matching.
        """

        let userPrompt = """
        QUERY: \(query)

        DOCUMENT STRUCTURE:
        \(treeContext.prefix(6000))

        Identify relevant sections. Return JSON array:
        [
          {"node_id": "section-0", "relevance": 0.9, "reasoning": "Contains..."},
          {"node_id": "section-2", "relevance": 0.7, "reasoning": "Mentions..."}
        ]

        Return only the JSON array.
        """

        let response = try await provider.generate(
            systemPrompt: systemPrompt,
            userMessage: userPrompt,
            temperature: 0.3
        )

        let selections = parseNodeSelection(response)

        var results: [SearchResult] = []

        for (nodeID, relevance, reasoning) in selections {
            guard let node = tree.find(id: nodeID) else { continue }

            let path = tree.root.pathTo(id: nodeID)?.map { $0.title } ?? []

            var answer: String? = nil
            if config.generateAnswers && !node.content.isEmpty {
                answer = try? await generateAnswer(query: query, content: node.content, provider: provider)
            }

            results.append(SearchResult(
                node: node,
                relevance: relevance,
                reasoning: reasoning,
                path: path,
                answer: answer
            ))
        }

        return results.sorted { $0.relevance > $1.relevance }
    }

    private func parseNodeSelection(_ response: String) -> [(nodeID: String, relevance: Float, reasoning: String)] {
        struct Selection: Decodable {
            let node_id: String
            let relevance: Float
            let reasoning: String
        }

        let jsonString: String
        if let start = response.firstIndex(of: "["),
           let end = response.lastIndex(of: "]") {
            jsonString = String(response[start...end])
        } else {
            jsonString = response
        }

        guard let data = jsonString.data(using: .utf8) else { return [] }

        do {
            let selections = try JSONDecoder().decode([Selection].self, from: data)
            return selections
                .filter { $0.relevance >= config.minRelevance }
                .map { ($0.node_id, $0.relevance, $0.reasoning) }
        } catch {
            return []
        }
    }

    private func generateAnswer(query: String, content: String, provider: LLMProvider) async throws -> String {
        try await provider.generate(
            systemPrompt: "Answer concisely based on the content.",
            userMessage: "QUERY: \(query)\n\nCONTENT:\n\(content.prefix(3000))",
            temperature: 0.3
        )
    }

    // MARK: - Keyword Search (fallback)

    private func searchWithKeywords(query: String, tree: PageTree) -> [SearchResult] {
        let queryWords = query.lowercased().split(separator: " ").map(String.init)

        var results: [SearchResult] = []

        for node in tree.root.flatten() {
            let text = (node.title + " " + node.summary + " " + node.content).lowercased()

            var matches = 0
            for word in queryWords where word.count > 2 {
                if text.contains(word) {
                    matches += 1
                }
            }

            if matches > 0 {
                let relevance = Float(matches) / Float(queryWords.count)
                let path = tree.root.pathTo(id: node.id)?.map { $0.title } ?? []

                results.append(SearchResult(
                    node: node,
                    relevance: min(relevance, 1.0),
                    reasoning: "Contains \(matches) matching keywords",
                    path: path,
                    answer: nil
                ))
            }
        }

        return results.sorted { $0.relevance > $1.relevance }
    }

    // MARK: - Specialized Searches

    /// Find content by speaker
    public func findBySpeaker(_ speaker: String, in tree: PageTree) -> [SearchResult] {
        tree.nodesWithSpeakers([speaker]).map { node in
            SearchResult(
                node: node,
                relevance: 1.0,
                reasoning: "Contains speech from \(speaker)",
                path: tree.root.pathTo(id: node.id)?.map { $0.title } ?? []
            )
        }
    }

    /// Find content in time range
    public func findByTimeRange(_ range: TimeRange, in tree: PageTree) -> [SearchResult] {
        tree.nodesInTimeRange(range).map { node in
            SearchResult(
                node: node,
                relevance: 1.0,
                reasoning: "Within time range \(range.formatted)",
                path: tree.root.pathTo(id: node.id)?.map { $0.title } ?? []
            )
        }
    }
}
