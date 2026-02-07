import Foundation

// MARK: - Segment

/// A segment of content to be indexed
/// This is the input format for building a PageTree
public struct Segment: Sendable, Identifiable {
    /// Unique identifier
    public let id: String

    /// The text content
    public let text: String

    /// Start time in seconds (for time-based content)
    public let timestamp: TimeInterval

    /// End time in seconds
    public let endTimestamp: TimeInterval

    /// Speaker identifier (e.g., "Speaker_0", "john@example.com")
    public let speakerID: String?

    /// Speaker display name
    public let speakerName: String?

    /// Page number (for document-based content)
    public let pageNumber: Int?

    /// Custom metadata
    public var metadata: [String: String]

    public init(
        id: String = UUID().uuidString,
        text: String,
        timestamp: TimeInterval = 0,
        endTimestamp: TimeInterval = 0,
        speakerID: String? = nil,
        speakerName: String? = nil,
        pageNumber: Int? = nil,
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.text = text
        self.timestamp = timestamp
        self.endTimestamp = endTimestamp > timestamp ? endTimestamp : timestamp + 5.0
        self.speakerID = speakerID
        self.speakerName = speakerName
        self.pageNumber = pageNumber
        self.metadata = metadata
    }

    /// Duration of this segment
    public var duration: TimeInterval {
        endTimestamp - timestamp
    }

    /// Display name for speaker
    public var displaySpeaker: String? {
        speakerName ?? speakerID
    }
}

// MARK: - Segment Collections

extension Array where Element == Segment {
    /// Total duration of all segments
    public var totalDuration: TimeInterval? {
        guard let first = first, let last = last else { return nil }
        return last.endTimestamp - first.timestamp
    }

    /// All unique speakers
    public var allSpeakers: [String] {
        let speakers = Set(compactMap { $0.displaySpeaker })
        return speakers.sorted()
    }

    /// Full text concatenated
    public var fullText: String {
        map { $0.text }.joined(separator: " ")
    }

    /// Segments by speaker
    public func bySpeaker(_ speaker: String) -> [Segment] {
        filter { $0.displaySpeaker?.lowercased() == speaker.lowercased() }
    }

    /// Segments in time range
    public func inTimeRange(_ range: TimeRange) -> [Segment] {
        filter { segment in
            let segmentRange = TimeRange(start: segment.timestamp, end: segment.endTimestamp)
            return segmentRange.overlaps(range)
        }
    }
}
