import Foundation
import NaturalLanguage

// MARK: - PageIndexBuilder

/// Builds a PageTree from content segments
/// Uses NLP and optional LLM for topic detection and summarization
public final class PageIndexBuilder: @unchecked Sendable {

    // MARK: - Configuration

    public struct Config: Sendable {
        /// Minimum segments per topic section
        public var minSegmentsPerSection: Int = 3

        /// Maximum segments per section before splitting
        public var maxSegmentsPerSection: Int = 20

        /// Whether to use LLM for topic detection
        public var useLLMForTopics: Bool = true

        /// Whether to generate summaries for each section
        public var generateSummaries: Bool = true

        /// Similarity threshold for topic grouping (0.0-1.0)
        public var topicSimilarityThreshold: Double = 0.5

        /// Content type for the generated tree
        public var contentType: PageTree.ContentType = .transcript

        public init() {}
    }

    // MARK: - Properties

    private let config: Config
    private let llmProvider: LLMProvider?
    private let embedder: NLEmbedding?

    // MARK: - Initialization

    /// Initialize with optional LLM provider
    /// - Parameters:
    ///   - config: Build configuration
    ///   - llmProvider: LLM provider for enhanced topic detection (nil for NLP-only mode)
    public init(config: Config = Config(), llmProvider: LLMProvider? = nil) {
        self.config = config
        self.llmProvider = llmProvider
        self.embedder = NLEmbedding.sentenceEmbedding(for: .english)
    }

    // MARK: - Build

    /// Build a PageTree from segments
    /// - Parameters:
    ///   - segments: Content segments to index
    ///   - title: Title for the tree
    /// - Returns: A hierarchical PageTree
    public func build(segments: [Segment], title: String) async throws -> PageTree {
        guard !segments.isEmpty else {
            throw PageIndexError.emptyInput
        }

        print("📚 PageIndex: Building tree from \(segments.count) segments...")

        // Step 1: Identify topic boundaries
        let useLLM = config.useLLMForTopics && llmProvider != nil
        let boundaries = await identifyTopicBoundaries(segments: segments, useLLM: useLLM)
        print("📚 PageIndex: Found \(boundaries.count) topic boundaries")

        // Step 2: Group segments into sections
        let sections = groupIntoSections(segments: segments, boundaries: boundaries)
        print("📚 PageIndex: Created \(sections.count) sections")

        // Step 3: Generate summaries (if LLM available and enabled)
        var summarizedSections = sections
        if config.generateSummaries && llmProvider != nil {
            summarizedSections = await generateSummaries(for: sections)
        }

        // Step 4: Build the tree
        let root = buildTree(from: summarizedSections, segments: segments)

        let tree = PageTree(
            title: title,
            contentType: config.contentType,
            root: root,
            totalDuration: segments.totalDuration,
            totalItems: segments.count
        )

        print("📚 PageIndex: Tree built - \(tree.nodeCount) nodes, depth \(tree.maxDepth)")
        return tree
    }

    // MARK: - Topic Detection

    private func identifyTopicBoundaries(segments: [Segment], useLLM: Bool) async -> [Int] {
        var boundaries: [Int] = [0]

        if useLLM, let provider = llmProvider {
            boundaries = await detectTopicsWithLLM(segments: segments, provider: provider)
        } else {
            boundaries = detectTopicsWithNLP(segments: segments)
        }

        return boundaries.sorted()
    }

    /// NLP-based topic detection using embeddings
    private func detectTopicsWithNLP(segments: [Segment]) -> [Int] {
        var boundaries: [Int] = [0]

        guard let embedder = embedder, segments.count > 1 else {
            return boundaries
        }

        for i in 1..<segments.count {
            let prev = segments[i-1].text
            let curr = segments[i].text

            guard let prevVec = embedder.vector(for: prev),
                  let currVec = embedder.vector(for: curr) else {
                continue
            }

            let similarity = cosineSimilarity(prevVec, currVec)

            // Detect topic shift
            if similarity < config.topicSimilarityThreshold {
                let speakerChanged = segments[i].speakerID != segments[i-1].speakerID

                if speakerChanged || similarity < config.topicSimilarityThreshold * 0.8 {
                    boundaries.append(i)
                }
            }
        }

        return boundaries
    }

    /// LLM-based topic detection
    private func detectTopicsWithLLM(segments: [Segment], provider: LLMProvider) async -> [Int] {
        let compactTranscript = segments.enumerated().map { idx, seg in
            let speaker = seg.displaySpeaker ?? "Speaker"
            return "[\(idx)] \(speaker): \(seg.text)"
        }.joined(separator: "\n")

        let systemPrompt = "You identify topic boundaries in transcripts. Return only valid JSON arrays of integers."

        let userPrompt = """
        Analyze this transcript and identify where major topic changes occur.
        Return ONLY a JSON array of segment indices where new topics begin.

        Rules:
        - First topic always starts at index 0
        - Identify 3-8 major topics (not too granular)
        - Look for clear shifts in subject matter

        TRANSCRIPT:
        \(compactTranscript.prefix(8000))

        Return JSON array of indices, e.g.: [0, 12, 25, 41]
        """

        do {
            let response = try await provider.generate(
                systemPrompt: systemPrompt,
                userMessage: userPrompt,
                temperature: 0.3
            )

            // Parse JSON array
            if let data = response.data(using: .utf8),
               let indices = try? JSONDecoder().decode([Int].self, from: data) {
                return indices.filter { $0 >= 0 && $0 < segments.count }
            }

            // Try regex extraction
            if let regex = try? NSRegularExpression(pattern: "\\[[\\d,\\s]+\\]", options: []),
               let match = regex.firstMatch(in: response, options: [], range: NSRange(response.startIndex..., in: response)),
               let range = Range(match.range, in: response) {
                let jsonString = String(response[range])
                if let data = jsonString.data(using: .utf8),
                   let indices = try? JSONDecoder().decode([Int].self, from: data) {
                    return indices.filter { $0 >= 0 && $0 < segments.count }
                }
            }
        } catch {
            print("📚 PageIndex: LLM topic detection failed: \(error.localizedDescription)")
        }

        return detectTopicsWithNLP(segments: segments)
    }

    // MARK: - Section Grouping

    private struct Section {
        var title: String
        var summary: String
        var startIndex: Int
        var endIndex: Int
        var segments: [Segment]
        var speakers: Set<String>
    }

    private func groupIntoSections(segments: [Segment], boundaries: [Int]) -> [Section] {
        var sections: [Section] = []
        let sortedBoundaries = boundaries.sorted()

        for i in 0..<sortedBoundaries.count {
            let startIdx = sortedBoundaries[i]
            let endIdx = (i + 1 < sortedBoundaries.count) ? sortedBoundaries[i + 1] - 1 : segments.count - 1

            guard startIdx <= endIdx && startIdx < segments.count else { continue }

            let sectionSegments = Array(segments[startIdx...min(endIdx, segments.count - 1)])

            var speakers = Set<String>()
            for seg in sectionSegments {
                if let name = seg.displaySpeaker {
                    speakers.insert(name)
                }
            }

            let title = generateTitle(from: sectionSegments.first?.text ?? "")

            sections.append(Section(
                title: title,
                summary: "",
                startIndex: startIdx,
                endIndex: endIdx,
                segments: sectionSegments,
                speakers: speakers
            ))
        }

        return sections
    }

    private func generateTitle(from text: String) -> String {
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text

        var nouns: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass) { tag, range in
            if let tag = tag, tag == .noun {
                nouns.append(String(text[range]))
            }
            return true
        }

        if nouns.isEmpty {
            let words = text.split(separator: " ").prefix(5)
            return words.joined(separator: " ") + "..."
        }

        return nouns.prefix(4).joined(separator: " ")
    }

    // MARK: - Summary Generation

    private func generateSummaries(for sections: [Section]) async -> [Section] {
        guard let provider = llmProvider else { return sections }

        var updated = sections

        for i in 0..<sections.count {
            let text = sections[i].segments.map { $0.text }.joined(separator: " ")

            do {
                let summary = try await provider.generate(
                    systemPrompt: "You create brief section summaries. 1-2 sentences max.",
                    userMessage: "Summarize: \(text.prefix(2000))",
                    temperature: 0.3
                )
                updated[i].summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)

                // Improve title
                let titleResponse = try await provider.generate(
                    systemPrompt: "Return only a 3-5 word topic title, no punctuation.",
                    userMessage: "Create title for: \(text.prefix(500))",
                    temperature: 0.3
                )
                updated[i].title = titleResponse.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                print("📚 PageIndex: Summary failed for section \(i): \(error)")
            }
        }

        return updated
    }

    // MARK: - Tree Building

    private func buildTree(from sections: [Section], segments: [Segment]) -> PageNode {
        var children: [PageNode] = []

        for (idx, section) in sections.enumerated() {
            var timeRange: TimeRange? = nil
            if let first = section.segments.first,
               let last = section.segments.last {
                timeRange = TimeRange(start: first.timestamp, end: last.endTimestamp)
            }

            let content = section.segments.map { $0.text }.joined(separator: "\n")

            let node = PageNode(
                id: "section-\(idx)",
                title: section.title,
                summary: section.summary,
                startIndex: section.startIndex,
                endIndex: section.endIndex,
                timeRange: timeRange,
                speakers: Array(section.speakers).sorted(),
                children: [],
                content: content,
                confidence: 0.9
            )
            children.append(node)
        }

        var rootTimeRange: TimeRange? = nil
        if let first = segments.first, let last = segments.last {
            rootTimeRange = TimeRange(start: first.timestamp, end: last.endTimestamp)
        }

        let allSpeakers = segments.allSpeakers

        return PageNode(
            id: "root",
            title: "Document",
            summary: "Full document with \(sections.count) sections",
            startIndex: 0,
            endIndex: segments.count - 1,
            timeRange: rootTimeRange,
            speakers: allSpeakers,
            children: children,
            content: "",
            confidence: 1.0
        )
    }

    // MARK: - Utilities

    private func cosineSimilarity(_ a: [Double], _ b: [Double]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }

        var dot: Double = 0
        var normA: Double = 0
        var normB: Double = 0

        for i in 0..<a.count {
            dot += a[i] * b[i]
            normA += a[i] * a[i]
            normB += b[i] * b[i]
        }

        let denominator = sqrt(normA) * sqrt(normB)
        return denominator > 0 ? dot / denominator : 0
    }
}

// MARK: - Errors

public enum PageIndexError: LocalizedError {
    case emptyInput
    case buildFailed(String)
    case noIndex
    case searchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "Cannot index empty content"
        case .buildFailed(let message):
            return "Build failed: \(message)"
        case .noIndex:
            return "No content has been indexed"
        case .searchFailed(let message):
            return "Search failed: \(message)"
        }
    }
}
