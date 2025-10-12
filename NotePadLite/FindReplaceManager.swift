import Foundation
import Combine
import AppKit

@MainActor
final class FindReplaceManager: ObservableObject {
    //var objectWillChange: ObservableObjectPublisher
    
    @Published var show: Bool = false

    @Published var findText: String = "" {
        didSet { updateMatches() }
    }

    @Published var replaceText: String = ""
    @Published private(set) var matches: [NSRange] = []
    @Published private(set) var currentIndex: Int = -1

    // MARK: - Matching logic
    func updateMatches() {
        // If no editor or empty query, clear matches
        guard !findText.isEmpty, let editor = EditorRegistry.shared.current else {
            matches = []
            currentIndex = -1
            return
        }

        let ns = editor.text as NSString
        var results: [NSRange] = []
        var searchRange = NSRange(location: 0, length: ns.length)

        while true {
            let found = ns.range(of: findText, options: [], range: searchRange)
            if found.location == NSNotFound { break }
            results.append(found)
            let next = found.location + found.length
            if next >= ns.length { break }
            searchRange = NSRange(location: next, length: ns.length - next)
        }

        matches = results
        currentIndex = matches.isEmpty ? -1 : 0
    }

    // MARK: - Navigation
    func goToNext() {
        //updateMatches()
        guard !matches.isEmpty else { return }
        currentIndex = (currentIndex + 1) % matches.count
        selectCurrentMatch()
    }

    func goToPrevious() {
        //updateMatches()
        guard !matches.isEmpty else { return }
        currentIndex = (currentIndex - 1 + matches.count) % matches.count
        selectCurrentMatch()
    }

    private func selectCurrentMatch() {
        guard currentIndex >= 0, currentIndex < matches.count else { return }
        EditorRegistry.shared.current?.select(range: matches[currentIndex])
    }

    // MARK: - Replace
    func replaceCurrent() {
        guard !findText.isEmpty, !matches.isEmpty, currentIndex >= 0, let editor = EditorRegistry.shared.current else { return }
        let range = matches[currentIndex]
        editor.replace(range: range, with: replaceText)

        // Small delay to let the editor update its textStorage and notify delegate/binding
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.01) { [weak self] in
            guard let self = self else { return }
            self.updateMatches()
            if !self.matches.isEmpty {
                // clamp currentIndex and select
                self.currentIndex = min(self.currentIndex, self.matches.count - 1)
                self.selectCurrentMatch()
            } else {
                self.currentIndex = -1
            }
        }
    }

    func replaceAll() {
        guard !findText.isEmpty, let editor = EditorRegistry.shared.current else { return }
        let newContent = (editor.text as NSString).replacingOccurrences(of: findText, with: replaceText)
        editor.setText(newContent)
        // update matches after replaceAll
        updateMatches()
    }
}
