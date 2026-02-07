# SwiftPageIndex

**RAGless document retrieval for Swift** - Find relevant content using hierarchical tree navigation + LLM reasoning instead of vector embeddings.

[![Swift 5.9+](https://img.shields.io/badge/Swift-5.9+-orange.svg)](https://swift.org)
[![Platform](https://img.shields.io/badge/Platform-macOS%2014%2B%20%7C%20iOS%2017%2B-blue.svg)](https://developer.apple.com)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

## Why PageIndex?

Traditional RAG (Retrieval-Augmented Generation) has problems:

| Issue | Traditional RAG | PageIndex |
|-------|-----------------|-----------|
| **Infrastructure** | Vector DB (Pinecone, Qdrant) | Simple JSON tree |
| **Chunking** | Arbitrary 512-token splits | Natural document boundaries |
| **Retrieval** | Similarity matching | LLM reasoning |
| **Results** | Opaque relevance scores | Traceable paths with sources |
| **Setup** | Embedding models, indexing pipelines | Just your documents + any LLM |

> **"Similarity ≠ Relevance"** - What we truly need in retrieval is *relevance*, and that requires *reasoning*.
>
> — [VectifyAI/PageIndex](https://github.com/VectifyAI/PageIndex)

## Quick Start

### Installation

Add to your `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/carlos-searchingbinary-com/SwiftPageIndex.git", from: "1.0.0")
]
```

### Basic Usage

```swift
import SwiftPageIndex

// 1. Create PageIndex (NLP-only mode, no LLM needed)
let pageIndex = PageIndex()

// 2. Create segments from your content
let segments = [
    Segment(text: "Welcome to the Q1 planning meeting.", timestamp: 0, endTimestamp: 5, speakerName: "Sarah"),
    Segment(text: "Our main goal is to launch the mobile app by March.", timestamp: 5, endTimestamp: 10, speakerName: "Sarah"),
    Segment(text: "John, can you give us an update on the backend?", timestamp: 10, endTimestamp: 15, speakerName: "Sarah"),
    Segment(text: "Sure. The API is 80% complete. We need to finish authentication.", timestamp: 15, endTimestamp: 20, speakerName: "John"),
    Segment(text: "I'll have OAuth implemented by next Friday.", timestamp: 20, endTimestamp: 25, speakerName: "John"),
]

// 3. Build the index
let tree = try await pageIndex.index(segments: segments, title: "Q1 Planning Meeting")

// 4. Search using keywords (NLP mode)
let results = try await pageIndex.search("What is John working on?")
print(results.best?.node.content)  // "Sure. The API is 80% complete..."

// 5. Filter by speaker
let johnSaid = pageIndex.findBySpeaker("John")

// 6. Filter by time range
let firstMinute = pageIndex.findByTimeRange(TimeRange.first(60))
```

### With LLM (Enhanced Mode)

```swift
// Implement the LLMProvider protocol for your LLM
class OpenAIProvider: LLMProvider {
    let name = "OpenAI"

    func generate(systemPrompt: String, userMessage: String, temperature: Float) async throws -> String {
        // Your OpenAI API call here
    }
}

// Create PageIndex with LLM for enhanced features
let pageIndex = PageIndex(llmProvider: OpenAIProvider())

// Now search uses LLM reasoning instead of keywords
let results = try await pageIndex.search("What commitments did John make?")

// Ask questions directly
let answer = try await pageIndex.ask("When is the deadline for the API?")
// → "John committed to having OAuth implemented by next Friday."
```

## Features

### 🌳 Hierarchical Tree Structure

Documents are organized into a natural tree structure:

```
Meeting Transcript
├── Topic: API Discussion (0:00 - 2:30)
│   ├── Summary: Discussed REST API design and authentication
│   └── Speakers: Sarah, John
├── Topic: Frontend Update (2:30 - 5:00)
│   ├── Summary: Mike presented the design system progress
│   └── Speakers: Sarah, Mike
└── Topic: Timeline & Deadlines (5:00 - 7:00)
    ├── Summary: Agreed on April 15th for API launch
    └── Speakers: Sarah, John, Mike
```

### 🔍 Multiple Search Modes

```swift
// Keyword search (no LLM required)
let results = try await pageIndex.search("authentication")

// LLM-powered reasoning (with LLMProvider)
let results = try await pageIndex.search("What security measures were discussed?")

// Filter by speaker
let sarahContent = pageIndex.findBySpeaker("Sarah")

// Filter by time range
let middle = pageIndex.findByTimeRange(TimeRange.minutes(2, to: 5))
```

### 💾 Persistence

```swift
// Save tree to file
try pageIndex.saveTree(to: URL(fileURLWithPath: "meeting.pageindex.json"))

// Load later
try pageIndex.loadTree(from: URL(fileURLWithPath: "meeting.pageindex.json"))
```

### 📊 Statistics & Export

```swift
// Get statistics
if let stats = pageIndex.statistics {
    print("Nodes: \(stats.nodeCount)")
    print("Depth: \(stats.maxDepth)")
    print("Speakers: \(stats.speakerCount)")
}

// Export table of contents
let toc = pageIndex.exportTableOfContents()
```

## API Reference

### Core Types

| Type | Description |
|------|-------------|
| `PageIndex` | Main facade - index, search, ask |
| `PageTree` | Hierarchical document tree |
| `PageNode` | Tree node with title, summary, content, time range |
| `Segment` | Input segment for indexing |
| `SearchResult` | Search result with relevance and reasoning |
| `TimeRange` | Time interval with overlap detection |

### LLMProvider Protocol

Implement this to use any LLM backend:

```swift
public protocol LLMProvider {
    func generate(systemPrompt: String, userMessage: String, temperature: Float) async throws -> String
    var isAvailable: Bool { get }
    var name: String { get }
}
```

### Configuration

```swift
// Builder configuration
var builderConfig = PageIndexBuilder.Config()
builderConfig.useLLMForTopics = true          // Use LLM for topic detection
builderConfig.generateSummaries = true         // Generate section summaries
builderConfig.topicSimilarityThreshold = 0.5   // NLP topic boundary threshold

// Searcher configuration
var searcherConfig = TreeSearcher.Config()
searcherConfig.maxResults = 5                  // Max results to return
searcherConfig.minRelevance = 0.3              // Minimum relevance score
searcherConfig.generateAnswers = true          // Generate answers from content

let pageIndex = PageIndex(
    llmProvider: myProvider,
    builderConfig: builderConfig,
    searcherConfig: searcherConfig
)
```

## Use Cases

### Meeting Transcripts
Index meeting recordings and find specific discussions, action items, or decisions.

### Documentation
Index technical documentation and navigate to relevant sections using natural language.

### Chat Logs
Index conversation history and find specific exchanges or topics.

### Research Papers
Index academic papers and find relevant sections by concept.

## Comparison with RAG

| Aspect | Traditional RAG | SwiftPageIndex |
|--------|-----------------|----------------|
| **Embedding Model** | Required (sentence-transformers) | Not needed |
| **Vector Database** | Required (Pinecone, Qdrant, etc.) | Not needed |
| **Chunking Strategy** | Critical, affects quality | Natural boundaries |
| **Query Understanding** | Limited (similarity) | Full reasoning |
| **Source Attribution** | Difficult | Built-in (paths, time refs) |
| **Offline/On-Device** | Challenging | Easy (works with any LLM) |
| **Setup Complexity** | High | Low |

## Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

## Credits

Inspired by [VectifyAI/PageIndex](https://github.com/VectifyAI/PageIndex) and the concept that **reasoning-based retrieval** outperforms similarity-based approaches for finding relevant content.

## License

MIT License - see [LICENSE](LICENSE) for details.

---

Made with ❤️ for the Swift community
