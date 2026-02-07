import Foundation

// MARK: - TimeRange

/// Codable wrapper for time ranges (replaces ClosedRange<TimeInterval>)
public struct TimeRange: Codable, Hashable, Sendable {
    /// Start time in seconds
    public let start: TimeInterval

    /// End time in seconds
    public let end: TimeInterval

    public init(start: TimeInterval, end: TimeInterval) {
        self.start = start
        self.end = end
    }

    public init(_ range: ClosedRange<TimeInterval>) {
        self.start = range.lowerBound
        self.end = range.upperBound
    }

    /// Convert to ClosedRange
    public var asClosedRange: ClosedRange<TimeInterval> {
        start...end
    }

    /// Duration in seconds
    public var duration: TimeInterval {
        end - start
    }

    /// Check if this range overlaps with another
    public func overlaps(_ other: TimeRange) -> Bool {
        start <= other.end && other.start <= end
    }

    /// Check if this range contains a specific time
    public func contains(_ time: TimeInterval) -> Bool {
        time >= start && time <= end
    }

    /// Formatted string representation (HH:MM:SS - HH:MM:SS)
    public var formatted: String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.zeroFormattingBehavior = .pad

        let startStr = formatter.string(from: start) ?? "0:00:00"
        let endStr = formatter.string(from: end) ?? "0:00:00"
        return "\(startStr) - \(endStr)"
    }
}

// MARK: - Convenience Extensions

extension TimeRange {
    /// Create a range from minutes
    public static func minutes(_ start: Double, to end: Double) -> TimeRange {
        TimeRange(start: start * 60, end: end * 60)
    }

    /// Create a range representing the first N seconds
    public static func first(_ seconds: TimeInterval) -> TimeRange {
        TimeRange(start: 0, end: seconds)
    }
}
