
import Foundation

// Mocking the Document struct for the simulation
struct Document {
    var title: String
}

// Global state simulation
var documents: [Document] = []

// The EXACT logic from DocumentManager.swift
func newDocument() -> String {
    let titles = Set(documents.map { $0.title })
    
    var name = "Untitled"
    if titles.contains(name) {
        var i = 2
        while true {
            let candidate = "Untitled \(i)"
            if !titles.contains(candidate) {
                name = candidate
                break
            }
            i += 1
        }
    }
    
    // Simulate adding the document
    let doc = Document(title: name)
    documents.append(doc)
    return name
}

func runExtendedTest() {
    print("--- Extended Verification (10+ Tabs) ---")
    
    // 1. Create 10 documents
    print("Creating 10 documents...")
    for i in 1...10 {
        let name = newDocument()
        print("  Created: \(name)")
    }
    
    let expectedTitles = ["Untitled"] + (2...10).map { "Untitled \($0)" }
    let currentTitles = documents.map { $0.title }
    
    // Verify all 10 exist and are unique
    assert(Set(currentTitles).count == 10, "Should have 10 unique titles")
    assert(currentTitles == expectedTitles, "Titles should be sequential: \(expectedTitles)")
    print("✅ Successfully created 10 sequential documents.")
    
    // 2. Randomly delete some to create gaps
    print("\nCreating gaps (closing #3, #7, #1)...")
    // Remove by name to be precise
    documents.removeAll { ["Untitled 3", "Untitled 7", "Untitled"].contains($0.title) }
    
    print("Current state: \(documents.map { $0.title })")
    
    // 3. Fill the gaps
    print("\nFilling gaps...")
    
    // Gap 1: Should be "Untitled" (since we deleted it)
    let fill1 = newDocument()
    print("  Filled: \(fill1)")
    assert(fill1 == "Untitled", "Should fill 'Untitled' first")
    
    // Gap 2: Should be "Untitled 3"
    let fill2 = newDocument()
    print("  Filled: \(fill2)")
    assert(fill2 == "Untitled 3", "Should fill 'Untitled 3' next")
    
    // Gap 3: Should be "Untitled 7"
    let fill3 = newDocument()
    print("  Filled: \(fill3)")
    assert(fill3 == "Untitled 7", "Should fill 'Untitled 7' last")
    
    // 4. Create one more (should be #11)
    let next = newDocument()
    print("  Next new: \(next)")
    assert(next == "Untitled 11", "Should continue sequence at 11")
    
    print("\n✅ All extended checks passed.")
}

runExtendedTest()
