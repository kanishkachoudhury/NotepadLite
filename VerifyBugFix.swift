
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

// Test Runner
func runTest() {
    print("--- Verifying Bug 1 Fix ---")
    
    // Step 1: Create "Untitled"
    let d1 = newDocument()
    print("1. Created: \(d1)")
    assert(d1 == "Untitled", "First doc should be 'Untitled'")
    
    // Step 2: Create "Untitled 2"
    let d2 = newDocument()
    print("2. Created: \(d2)")
    assert(d2 == "Untitled 2", "Second doc should be 'Untitled 2'")
    
    // Step 3: Create "Untitled 3"
    let d3 = newDocument()
    print("3. Created: \(d3)")
    assert(d3 == "Untitled 3", "Third doc should be 'Untitled 3'")
    
    // Step 4: Delete "Untitled" (The gap creation)
    print("4. Closing 'Untitled'...")
    documents.removeAll { $0.title == "Untitled" }
    
    // Current state: ["Untitled 2", "Untitled 3"]
    
    // Step 5: Create new document - SHOULD BE "Untitled" (filling the gap)
    let d4 = newDocument()
    print("5. Created: \(d4)")
    
    if d4 == "Untitled" {
        print("✅ SUCCESS: Correctly filled the gap with 'Untitled'")
    } else if d4 == "Untitled 2" {
        print("❌ FAIL: Collision detected! Created 'Untitled 2' which already exists.")
    } else {
        print("⚠️ NOTE: Created '\(d4)'. This is valid if we aren't filling gaps, but we want to avoid collisions.")
    }
    
    // Step 6: Delete "Untitled 2"
    print("6. Closing 'Untitled 2'...")
    documents.removeAll { $0.title == "Untitled 2" }
    
    // Current state: ["Untitled 3", "Untitled"] (order depends on array but logic uses Set)
    
    // Step 7: Create new document - SHOULD BE "Untitled 2"
    let d5 = newDocument()
    print("7. Created: \(d5)")
    assert(d5 == "Untitled 2", "Should fill the 'Untitled 2' gap")
    
    print("\nAll checks passed.")
}

runTest()
