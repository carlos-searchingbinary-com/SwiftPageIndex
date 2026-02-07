import Foundation

// MARK: - PageIndex

/// Main facade for SwiftPageIndex - RAGless document retrieval
///
/// PageIndex uses hierarchical tree structure + LLM reasoning instead of
/// vector embeddings for document search. This provides:
/// - No vector database needed
/// - Natural document boundaries (not arbitrary chunks)
/// - Traceable results with source references
/// - Works with any LLM backend
///
/// ## Quick Start
/// ```swift
/// // Create PageIndex with your LLM provider
/// let pageIndex = PageIndex(llmProvider: myProvider)
///
/// // Index some content
/// let segments = [
///     Segment(text: "Welcome to the meeting", timestamp: 0, endTimestamp: 5),
///     Segment(text: "Let's discuss the roadmap", timestamp: 5, endTimestamp: 10),
///     // ...
/// ]
/// let tree = try await pageIndex.index(segments: segments, title: "Q1 Planning")
///
/// // Search using reasoning
/// let results = try await pageIndex.search("What was discussed about roadmap?")
///
/// // Or ask a question directly
/// let answer = try await pageIndex.ask("When is the deadline?")
/// ```
public final class PageIndex: @unchecked Sendable {

    // MARK: - Properties

    /// Currently indexed tree
    public private(set) var currentTree: PageTree?

    /// The LLM provider (nil for NLP-only mode)
    public let llmProvider: LLMProvider?

    private let builder: PageIndexBuilder
    private let searcher: TreeSearcher

    // MARK: - Initialization

    /// Initialize PageIndex
    /// - Parameters:
    ///   - llmProvider: LLM provider for enhanced features (nil for NLP-only mode)
    ///   - builderConfig: Configuration for index building
    ///   - searcherConfig: Configuration for search
    public init(
        llmProvider: LLMProvider? = nil,
        builderConfig: PageIndexBuilder.Config = PageIndexBuilder.Config(),
        searcherConfig: TreeSearcher.Config = TreeSearcher.Config()
    ) {
        self.llmProvider = llmProvider
        self.builder = PageIndexBuilder(config: builderConfig, llmProvider: llmProvider)
        self.searcher = TreeSearcher(config: searcherConfig, llmProvider: llmProvider)
    }

    // MARK: - Indexing

    /// Index segments into a searchable tree
    /// - Parameters:
    ///   - segments: Content segments to index
    ///   - title: Title for the document
    /// - Returns: The generated PageTree
    @discardableResult
    public func index(segments: [Segment], title: String) async throws -> PageTree {
        let tree = try await builder.build(segments: segments, title: title)
        currentTree = tree
        return tree
    }

    /// Load a previously saved tree
    /// - Parameter url: File URL to load from
    public func loadTree(from url: URL) throws {
        currentTree = try PageTree.load(from: url)
    }

    /// Save current tree to file
    /// - Parameter url: File URL to save to
    public func saveTree(to url: URL) throws {
        guard let tree = currentTree else {
            throw PageIndexError.noIndex
        }
        try tree.save(to: url)
    }

    /// Clear the current tree
    public func clear() {
        currentTree = nil
    }

    // MARK: - Search

    /// Search for relevant content
    /// - Parameter query: Search query
    /// - Returns: Search results with relevance scores
    public func search(_ query: String) async throws -> SearchResults {
        guard let tree = currentTree else {
            throw PageIndexError.noIndex
        }
        return try await searcher.search(query: query, in: tree)
    }

    /// Search in a specific tree
    /// - Parameters:
    ///   - query: Search query
    ///   - tree: Tree to search in
    /// - Returns: Search results
    public func search(_ query: String, in tree: PageTree) async throws -> SearchResults {
        return try await searcher.search(query: query, in: tree)
    }

    // MARK: - Ask

    /// Ask a question about the indexed content
    /// - Parameter question: The question to answer
    /// - Returns: Answer based on the content
    public func ask(_ question: String) async throws -> String {
        let results = try await search(question)

        if results.isEmpty {
            return "I couldn't find relevant information to answer that question."
        }

        // Use answer if available
        if let answer = results.best?.answer, !answer.isEmpty {
            return answer
        }

        // Generate answer from content
        guard let provider = llmProvider else {
            // No LLM, return content directly
            return results.results.prefix(2).map { result in
                "[\(result.node.title)]: \(result.node.content.prefix(200))..."
            }.joined(separator: "\n\n")
        }

        let context = results.results.prefix(3).map { result in
            "[\(result.node.title)]\n\(result.node.content.prefix(500))"
        }.joined(separator: "\n\n")

        return try await provider.generate(
            systemPrompt: "Answer based on the content. Cite which section.",
            userMessage: "QUESTION: \(question)\n\nCONTENT:\n\(context)",
            temperature: 0.3
        )
    }

    // MARK: - Convenience Methods

    /// Find content by speaker
    /// - Parameter speaker: Speaker name or ID
    /// - Returns: All content from that speaker
    public func findBySpeaker(_ speaker: String) -> [SearchResult] {
        guard let tree = currentTree else { return [] }
        return searcher.findBySpeaker(speaker, in: tree)
    }

    /// Find content in time range
    /// - Parameter range: Time range to search
    /// - Returns: All content in that range
    public func findByTimeRange(_ range: TimeRange) -> [SearchResult] {
        guard let tree = currentTree else { return [] }
        return searcher.findByTimeRange(range, in: tree)
    }

    /// Get all topics
    /// - Returns: List of topics with metadata
    public func getTopics() -> [(title: String, timeRange: TimeRange?, speakers: [String])] {
        guard let tree = currentTree else { return [] }
        return tree.topics.map { ($0.title, $0.timeRange, $0.speakers) }
    }

    /// Get statistics about the current index
    public var statistics: PageTree.Statistics? {
        currentTree?.statistics
    }

    /// Export current tree as table of contents
    public func exportTableOfContents() -> String? {
        currentTree?.toTableOfContents()
    }
}

// MARK: - Convenience Extensions

extension PageIndex {
    /// Quick index and ask in one call
    public func quickAsk(
        _ question: String,
        segments: [Segment],
        title: String = "Document"
    ) async throws -> String {
        try await index(segments: segments, title: title)
        return try await ask(question)
    }
}
