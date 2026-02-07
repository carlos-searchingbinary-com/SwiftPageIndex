import Foundation

// MARK: - PageNode

/// A node in the hierarchical document tree
/// Represents a section of content with metadata for navigation
public struct PageNode: Codable, Identifiable, Hashable, Sendable {
    /// Unique identifier for this node
    public let id: String

    /// Section title or topic
    public let title: String

    /// AI-generated summary of this section's content
    public let summary: String

    /// Start index (page number for PDFs, segment index for transcripts)
    public let startIndex: Int

    /// End index (inclusive)
    public let endIndex: Int

    /// Time range for transcript-based content
    public let timeRange: TimeRange?

    /// Speakers mentioned in this section (for transcripts)
    public let speakers: [String]

    /// Child sections (nested hierarchy)
    public var children: [PageNode]

    /// The actual content of this section
    public let content: String

    /// Confidence score for this node's boundaries (0.0-1.0)
    public let confidence: Float

    /// Custom metadata (extensible)
    public var metadata: [String: String]

    // MARK: - Initialization

    public init(
        id: String = UUID().uuidString,
        title: String,
        summary: String = "",
        startIndex: Int = 0,
        endIndex: Int = 0,
        timeRange: TimeRange? = nil,
        speakers: [String] = [],
        children: [PageNode] = [],
        content: String = "",
        confidence: Float = 1.0,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.startIndex = startIndex
        self.endIndex = endIndex
        self.timeRange = timeRange
        self.speakers = speakers
        self.children = children
        self.content = content
        self.confidence = confidence
        self.metadata = metadata
    }

    /// Convenience initializer with ClosedRange
    public init(
        id: String = UUID().uuidString,
        title: String,
        summary: String = "",
        startIndex: Int = 0,
        endIndex: Int = 0,
        timeRange: ClosedRange<TimeInterval>?,
        speakers: [String] = [],
        children: [PageNode] = [],
        content: String = "",
        confidence: Float = 1.0,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.startIndex = startIndex
        self.endIndex = endIndex
        self.timeRange = timeRange.map { TimeRange($0) }
        self.speakers = speakers
        self.children = children
        self.content = content
        self.confidence = confidence
        self.metadata = metadata
    }

    // MARK: - Computed Properties

    /// Whether this node has children
    public var hasChildren: Bool {
        !children.isEmpty
    }

    /// Whether this is a leaf node
    public var isLeaf: Bool {
        children.isEmpty
    }

    /// Total number of descendants (recursive)
    public var descendantCount: Int {
        children.reduce(0) { $0 + 1 + $1.descendantCount }
    }

    /// Formatted time range string
    public var formattedTimeRange: String? {
        timeRange?.formatted
    }

    /// Duration of this section in seconds
    public var duration: TimeInterval? {
        timeRange?.duration
    }

    // MARK: - Hashable

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: PageNode, rhs: PageNode) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Tree Traversal

extension PageNode {
    /// Find a node by ID in this subtree
    public func find(id: String) -> PageNode? {
        if self.id == id { return self }
        for child in children {
            if let found = child.find(id: id) {
                return found
            }
        }
        return nil
    }

    /// Get all nodes as a flat array (pre-order traversal)
    public func flatten() -> [PageNode] {
        var result = [self]
        for child in children {
            result.append(contentsOf: child.flatten())
        }
        return result
    }

    /// Get the path from this node to a node with given ID
    public func pathTo(id: String) -> [PageNode]? {
        if self.id == id { return [self] }
        for child in children {
            if let path = child.pathTo(id: id) {
                return [self] + path
            }
        }
        return nil
    }

    /// Filter nodes matching a predicate
    public func filter(_ predicate: (PageNode) -> Bool) -> [PageNode] {
        var result: [PageNode] = []
        if predicate(self) {
            result.append(self)
        }
        for child in children {
            result.append(contentsOf: child.filter(predicate))
        }
        return result
    }

    /// Map over all nodes
    public func map<T>(_ transform: (PageNode) -> T) -> [T] {
        var result = [transform(self)]
        for child in children {
            result.append(contentsOf: child.map(transform))
        }
        return result
    }
}

// MARK: - JSON Serialization

extension PageNode {
    /// Serialize to JSON data
    public func toJSON(prettyPrinted: Bool = true) throws -> Data {
        let encoder = JSONEncoder()
        if prettyPrinted {
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        }
        return try encoder.encode(self)
    }

    /// Deserialize from JSON data
    public static func fromJSON(_ data: Data) throws -> PageNode {
        let decoder = JSONDecoder()
        return try decoder.decode(PageNode.self, from: data)
    }

    /// Compact string representation for LLM context (without content)
    public func toCompactString(indent: Int = 0) -> String {
        let prefix = String(repeating: "  ", count: indent)
        var lines = ["\(prefix)[\(id)] \(title)"]

        if let timeStr = formattedTimeRange {
            lines[0] += " (\(timeStr))"
        }

        if !speakers.isEmpty {
            lines.append("\(prefix)  Speakers: \(speakers.joined(separator: ", "))")
        }

        if !summary.isEmpty {
            lines.append("\(prefix)  Summary: \(summary)")
        }

        for child in children {
            lines.append(child.toCompactString(indent: indent + 1))
        }

        return lines.joined(separator: "\n")
    }
}
