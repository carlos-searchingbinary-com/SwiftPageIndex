import Foundation

// MARK: - PageTree

/// A complete hierarchical index of a document
/// Contains the root node and metadata about the indexed content
public struct PageTree: Codable, Sendable {
    /// Unique identifier for this tree
    public let id: String

    /// Source document title
    public let title: String

    /// Type of content indexed
    public let contentType: ContentType

    /// Root node of the tree
    public var root: PageNode

    /// Creation timestamp
    public let createdAt: Date

    /// Total duration (for time-based content)
    public let totalDuration: TimeInterval?

    /// Total page/segment count
    public let totalItems: Int

    /// Version of the indexing algorithm
    public let version: String

    /// Custom metadata
    public var metadata: [String: String]

    // MARK: - Content Type

    public enum ContentType: String, Codable, Sendable {
        case pdf
        case transcript
        case markdown
        case text
        case html
        case custom
    }

    // MARK: - Initialization

    public init(
        id: String = UUID().uuidString,
        title: String,
        contentType: ContentType,
        root: PageNode,
        createdAt: Date = Date(),
        totalDuration: TimeInterval? = nil,
        totalItems: Int,
        version: String = "1.0",
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.contentType = contentType
        self.root = root
        self.createdAt = createdAt
        self.totalDuration = totalDuration
        self.totalItems = totalItems
        self.version = version
        self.metadata = metadata
    }

    // MARK: - Computed Properties

    /// Total number of nodes in the tree
    public var nodeCount: Int {
        1 + root.descendantCount
    }

    /// Get all leaf nodes (nodes without children)
    public var leafNodes: [PageNode] {
        root.filter { $0.children.isEmpty }
    }

    /// Get all unique speakers (for transcripts)
    public var allSpeakers: [String] {
        let speakers = Set(root.flatten().flatMap { $0.speakers })
        return Array(speakers).sorted()
    }

    /// Maximum depth of the tree
    public var maxDepth: Int {
        func depth(of node: PageNode) -> Int {
            if node.children.isEmpty { return 1 }
            return 1 + node.children.map { depth(of: $0) }.max()!
        }
        return depth(of: root)
    }

    /// All topics (first-level children)
    public var topics: [PageNode] {
        root.children
    }

    // MARK: - Search Methods

    /// Find node by ID
    public func find(id: String) -> PageNode? {
        root.find(id: id)
    }

    /// Find nodes containing specific speakers
    public func nodesWithSpeakers(_ speakers: [String]) -> [PageNode] {
        let speakerSet = Set(speakers.map { $0.lowercased() })
        return root.filter { node in
            !Set(node.speakers.map { $0.lowercased() }).intersection(speakerSet).isEmpty
        }
    }

    /// Find nodes within a time range
    public func nodesInTimeRange(_ range: TimeRange) -> [PageNode] {
        root.filter { node in
            guard let nodeRange = node.timeRange else { return false }
            return nodeRange.overlaps(range)
        }
    }

    /// Find nodes within a time range (convenience for ClosedRange)
    public func nodesInTimeRange(_ range: ClosedRange<TimeInterval>) -> [PageNode] {
        nodesInTimeRange(TimeRange(range))
    }

    /// Find nodes by title (case-insensitive partial match)
    public func nodesWithTitle(containing text: String) -> [PageNode] {
        let lowercased = text.lowercased()
        return root.filter { $0.title.lowercased().contains(lowercased) }
    }

    /// Find nodes by content (case-insensitive partial match)
    public func nodesWithContent(containing text: String) -> [PageNode] {
        let lowercased = text.lowercased()
        return root.filter { $0.content.lowercased().contains(lowercased) }
    }

    // MARK: - Export Methods

    /// Get the compact tree structure for LLM context
    public func toCompactString() -> String {
        var lines = [
            "# \(title)",
            "Type: \(contentType.rawValue)",
            "Nodes: \(nodeCount)",
        ]

        if let duration = totalDuration {
            let formatter = DateComponentsFormatter()
            formatter.allowedUnits = [.hour, .minute, .second]
            if let str = formatter.string(from: duration) {
                lines.append("Duration: \(str)")
            }
        }

        if !allSpeakers.isEmpty {
            lines.append("Speakers: \(allSpeakers.joined(separator: ", "))")
        }

        lines.append("")
        lines.append("## Structure")
        lines.append(root.toCompactString())

        return lines.joined(separator: "\n")
    }

    /// Export as table of contents
    public func toTableOfContents() -> String {
        var lines = ["# \(title)", ""]

        func addNode(_ node: PageNode, level: Int) {
            let prefix = String(repeating: "  ", count: level)
            let bullet = level == 0 ? "##" : "-"
            var line = "\(prefix)\(bullet) \(node.title)"

            if let range = node.timeRange {
                line += " [\(range.formatted)]"
            }

            lines.append(line)

            for child in node.children {
                addNode(child, level: level + 1)
            }
        }

        for topic in root.children {
            addNode(topic, level: 0)
        }

        return lines.joined(separator: "\n")
    }
}

// MARK: - Serialization

extension PageTree {
    /// Serialize to JSON data
    public func toJSON(prettyPrinted: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// Deserialize from JSON data
    public static func fromJSON(_ data: Data) throws -> PageTree {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(PageTree.self, from: data)
    }

    /// Save to file
    public func save(to url: URL) throws {
        let data = try toJSON()
        try data.write(to: url)
    }

    /// Load from file
    public static func load(from url: URL) throws -> PageTree {
        let data = try Data(contentsOf: url)
        return try fromJSON(data)
    }
}

// MARK: - Statistics

extension PageTree {
    /// Statistics about the tree structure
    public struct Statistics: Sendable {
        public let nodeCount: Int
        public let maxDepth: Int
        public let avgChildrenPerNode: Double
        public let leafCount: Int
        public let speakerCount: Int
        public let avgSummaryLength: Double
        public let avgContentLength: Double
    }

    /// Calculate tree statistics
    public var statistics: Statistics {
        let allNodes = root.flatten()
        let nonLeafNodes = allNodes.filter { !$0.children.isEmpty }
        let avgChildren = nonLeafNodes.isEmpty ? 0 :
            Double(nonLeafNodes.reduce(0) { $0 + $1.children.count }) / Double(nonLeafNodes.count)
        let avgSummary = allNodes.isEmpty ? 0 :
            Double(allNodes.reduce(0) { $0 + $1.summary.count }) / Double(allNodes.count)
        let avgContent = allNodes.isEmpty ? 0 :
            Double(allNodes.reduce(0) { $0 + $1.content.count }) / Double(allNodes.count)

        return Statistics(
            nodeCount: nodeCount,
            maxDepth: maxDepth,
            avgChildrenPerNode: avgChildren,
            leafCount: leafNodes.count,
            speakerCount: allSpeakers.count,
            avgSummaryLength: avgSummary,
            avgContentLength: avgContent
        )
    }
}
