import Foundation

// MARK: - SearchResult

/// Result of a tree search query
public struct SearchResult: Sendable {
    /// The matching node
    public let node: PageNode

    /// Relevance score (0.0-1.0)
    public let relevance: Float

    /// Reasoning for why this node was selected
    public let reasoning: String

    /// Path from root to this node (titles)
    public let path: [String]

    /// Extracted answer or content snippet
    public let answer: String?

    /// Source reference (e.g., "Page 5" or "0:05:30")
    public var sourceReference: String? {
        if let range = node.timeRange {
            return range.formatted
        } else if node.startIndex > 0 {
            return "Page \(node.startIndex)"
        }
        return nil
    }

    public init(
        node: PageNode,
        relevance: Float,
        reasoning: String,
        path: [String] = [],
        answer: String? = nil
    ) {
        self.node = node
        self.relevance = relevance
        self.reasoning = reasoning
        self.path = path
        self.answer = answer
    }
}

// MARK: - SearchResult Formatting

extension SearchResult {
    /// Format as a readable string
    public var formatted: String {
        var lines: [String] = []

        lines.append("📍 \(node.title) (relevance: \(Int(relevance * 100))%)")

        if !path.isEmpty {
            lines.append("   Path: \(path.joined(separator: " > "))")
        }

        if let ref = sourceReference {
            lines.append("   Source: \(ref)")
        }

        if !reasoning.isEmpty {
            lines.append("   Reason: \(reasoning)")
        }

        if let ans = answer {
            lines.append("   Answer: \(ans)")
        }

        return lines.joined(separator: "\n")
    }
}

// MARK: - SearchResults Collection

/// A collection of search results with metadata
public struct SearchResults: Sendable {
    /// The query that produced these results
    public let query: String

    /// The results ordered by relevance
    public let results: [SearchResult]

    /// Time taken to search (seconds)
    public let searchTime: TimeInterval

    /// Whether the search used LLM reasoning
    public let usedLLM: Bool

    public init(
        query: String,
        results: [SearchResult],
        searchTime: TimeInterval = 0,
        usedLLM: Bool = false
    ) {
        self.query = query
        self.results = results
        self.searchTime = searchTime
        self.usedLLM = usedLLM
    }

    /// Whether any results were found
    public var isEmpty: Bool {
        results.isEmpty
    }

    /// Number of results
    public var count: Int {
        results.count
    }

    /// Best result (highest relevance)
    public var best: SearchResult? {
        results.first
    }
}
