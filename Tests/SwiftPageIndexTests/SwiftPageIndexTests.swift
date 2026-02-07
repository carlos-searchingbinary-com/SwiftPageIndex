import Testing
import Foundation
@testable import SwiftPageIndex

@Suite("PageIndex Core Tests")
struct PageIndexCoreTests {

    @Test("PageNode creation")
    func testPageNodeCreation() {
        let node = PageNode(
            title: "Test Section",
            summary: "This is a test",
            timeRange: TimeRange(start: 0, end: 60),
            speakers: ["John", "Sarah"]
        )

        #expect(node.title == "Test Section")
        #expect(node.speakers.count == 2)
        #expect(node.timeRange?.duration == 60)
        #expect(node.hasChildren == false)
    }

    @Test("PageNode tree traversal")
    func testPageNodeTraversal() {
        let leaf = PageNode(id: "leaf", title: "Leaf", summary: "")
        let child = PageNode(id: "child", title: "Child", summary: "", children: [leaf])
        let root = PageNode(id: "root", title: "Root", summary: "", children: [child])

        #expect(root.find(id: "leaf") != nil)
        #expect(root.flatten().count == 3)
        #expect(root.descendantCount == 2)
    }

    @Test("TimeRange operations")
    func testTimeRange() {
        let range1 = TimeRange(start: 0, end: 60)
        let range2 = TimeRange(start: 30, end: 90)
        let range3 = TimeRange(start: 100, end: 120)

        #expect(range1.overlaps(range2))
        #expect(!range1.overlaps(range3))
        #expect(range1.contains(30))
        #expect(!range1.contains(100))
    }

    @Test("PageTree creation")
    func testPageTreeCreation() {
        let child1 = PageNode(title: "Topic 1", summary: "", speakers: ["John"])
        let child2 = PageNode(title: "Topic 2", summary: "", speakers: ["Sarah"])
        let root = PageNode(title: "Meeting", summary: "", children: [child1, child2])

        let tree = PageTree(
            title: "Test Meeting",
            contentType: .transcript,
            root: root,
            totalItems: 50
        )

        #expect(tree.nodeCount == 3)
        #expect(tree.topics.count == 2)
        #expect(tree.allSpeakers.contains("John"))
    }

    @Test("PageTree serialization")
    func testSerialization() throws {
        let root = PageNode(title: "Root", summary: "Test", timeRange: TimeRange(start: 0, end: 60))
        let tree = PageTree(title: "Test", contentType: .transcript, root: root, totalItems: 10)

        let json = try tree.toJSON()
        let decoded = try PageTree.fromJSON(json)

        #expect(decoded.title == tree.title)
        #expect(decoded.nodeCount == tree.nodeCount)
    }

    @Test("PageTree speaker search")
    func testSpeakerSearch() {
        let node1 = PageNode(title: "Topic 1", summary: "", speakers: ["John", "Sarah"])
        let node2 = PageNode(title: "Topic 2", summary: "", speakers: ["Mike"])
        let root = PageNode(title: "Meeting", summary: "", children: [node1, node2])
        let tree = PageTree(title: "Test", contentType: .transcript, root: root, totalItems: 10)

        let johnNodes = tree.nodesWithSpeakers(["John"])
        #expect(johnNodes.count == 1)
        #expect(johnNodes.first?.title == "Topic 1")
    }

    @Test("Segment creation")
    func testSegmentCreation() {
        let segment = Segment(
            text: "Hello world",
            timestamp: 0,
            endTimestamp: 5,
            speakerName: "John"
        )

        #expect(segment.duration == 5)
        #expect(segment.displaySpeaker == "John")
    }

    @Test("Segment collection operations")
    func testSegmentCollections() {
        let segments = [
            Segment(text: "First", timestamp: 0, endTimestamp: 5, speakerName: "John"),
            Segment(text: "Second", timestamp: 5, endTimestamp: 10, speakerName: "Sarah"),
            Segment(text: "Third", timestamp: 10, endTimestamp: 15, speakerName: "John"),
        ]

        #expect(segments.allSpeakers.count == 2)
        #expect(segments.bySpeaker("John").count == 2)
        #expect(segments.totalDuration == 15)
    }
}

@Suite("PageIndex Builder Tests")
struct PageIndexBuilderTests {

    @Test("Build tree from segments (NLP mode)")
    func testBuildTreeNLP() async throws {
        let builder = PageIndexBuilder()

        let segments: [Segment] = [
            .init(text: "Hello everyone, let's discuss the API.", timestamp: 0, endTimestamp: 5),
            .init(text: "I think we should use REST.", timestamp: 5, endTimestamp: 10),
            .init(text: "What about authentication?", timestamp: 10, endTimestamp: 15),
            .init(text: "We should use OAuth 2.0.", timestamp: 15, endTimestamp: 20),
        ]

        let tree = try await builder.build(segments: segments, title: "API Meeting")

        #expect(tree.title == "API Meeting")
        #expect(tree.contentType == .transcript)
        #expect(tree.totalItems == 4)
        #expect(tree.nodeCount >= 1)
    }
}

@Suite("PageIndex Main Tests")
struct PageIndexMainTests {

    @Test("PageIndex initialization")
    func testInit() {
        let pageIndex = PageIndex()

        #expect(pageIndex.currentTree == nil)
        #expect(pageIndex.llmProvider == nil)
    }

    @Test("PageIndex with mock LLM")
    func testWithMockLLM() {
        let mock = MockLLMProvider()
        let pageIndex = PageIndex(llmProvider: mock)

        #expect(pageIndex.llmProvider != nil)
    }

    @Test("Index and search workflow")
    func testIndexAndSearch() async throws {
        let pageIndex = PageIndex()

        let segments: [Segment] = [
            .init(text: "The deadline is April 15th.", timestamp: 0, endTimestamp: 5),
            .init(text: "John will handle the backend.", timestamp: 5, endTimestamp: 10),
        ]

        try await pageIndex.index(segments: segments, title: "Project")

        #expect(pageIndex.currentTree != nil)

        let topics = pageIndex.getTopics()
        #expect(topics.count >= 1)
    }

    @Test("Empty input error")
    func testEmptyInputError() async {
        let pageIndex = PageIndex()

        do {
            try await pageIndex.index(segments: [], title: "Empty")
            #expect(Bool(false), "Should have thrown")
        } catch {
            #expect(error is PageIndexError)
        }
    }

    @Test("No index error")
    func testNoIndexError() async {
        let pageIndex = PageIndex()

        do {
            _ = try await pageIndex.search("test")
            #expect(Bool(false), "Should have thrown")
        } catch {
            #expect(error is PageIndexError)
        }
    }
}

@Suite("SearchResult Tests")
struct SearchResultTests {

    @Test("SearchResult creation")
    func testSearchResultCreation() {
        let node = PageNode(title: "Test", summary: "")
        let result = SearchResult(
            node: node,
            relevance: 0.85,
            reasoning: "Contains relevant info",
            path: ["Root", "Topic"],
            answer: "The answer is 42"
        )

        #expect(result.relevance == 0.85)
        #expect(result.path.count == 2)
        #expect(result.answer == "The answer is 42")
    }

    @Test("SearchResults collection")
    func testSearchResultsCollection() {
        let node = PageNode(title: "Test", summary: "")
        let result = SearchResult(node: node, relevance: 0.9, reasoning: "Match")

        let results = SearchResults(
            query: "test query",
            results: [result],
            searchTime: 0.5,
            usedLLM: true
        )

        #expect(results.count == 1)
        #expect(results.best?.relevance == 0.9)
        #expect(results.usedLLM)
    }
}
