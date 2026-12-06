import Foundation

func testLineCounting(input: String, visibleStartCharIndex: Int) {
    let utf16 = input.utf16
    let prefix = utf16.prefix(visibleStartCharIndex)
    let lineIndex = prefix.filter { $0 == 10 }.count + 1
    
    print("Input: \(input.debugDescription), Visible Start: \(visibleStartCharIndex)")
    print("Calculated Start Line Number: \(lineIndex)")
    
    // Manual verification logic
    let manualPrefix = input.prefix(visibleStartCharIndex)
    let manualCount = manualPrefix.filter { $0 == "\n" }.count + 1
    print("Expected: \(manualCount)")
    
    if lineIndex == manualCount {
        print("✅ PASS")
    } else {
        print("❌ FAIL")
    }
    print("---")
}

print("=== Testing Line Counting Logic ===\n")

testLineCounting(input: "", visibleStartCharIndex: 0)
testLineCounting(input: "Hello", visibleStartCharIndex: 0)
testLineCounting(input: "Hello\nWorld", visibleStartCharIndex: 0)
testLineCounting(input: "Hello\nWorld", visibleStartCharIndex: 6) // Index of 'W' (H=0,e=1,l=2,l=3,o=4,\n=5,W=6)
testLineCounting(input: "A\nB\nC", visibleStartCharIndex: 2) // Index of 'B'
testLineCounting(input: "A\nB\nC", visibleStartCharIndex: 4) // Index of 'C'
testLineCounting(input: "\n\n\n", visibleStartCharIndex: 3) // After last newline
testLineCounting(input: "Line1\nLine2", visibleStartCharIndex: 5) // At newline
testLineCounting(input: "Line1\nLine2", visibleStartCharIndex: 6) // Start of Line2

// Large file simulation
print("\n=== Large File Simulation ===")
var largeString = ""
for i in 0..<1000 {
    largeString += "Line \(i)\n"
}
// Test at line 500
// Approx length of "Line X\n" is ~7 chars. 500 * 7 = 3500.
let index = largeString.index(largeString.startIndex, offsetBy: 3500)
let charIndex = 3500
testLineCounting(input: largeString, visibleStartCharIndex: charIndex)
