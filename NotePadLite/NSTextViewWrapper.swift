import SwiftUI
import AppKit

struct NSTextViewWrapper: NSViewRepresentable {
    @Binding var text: String
    
    // Customization properties
    var font: NSFont = NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)
    var isEditable: Bool = true
    var onTextChange: ((String) -> Void)? = nil
    
    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let textView = NSTextView()
        
        // Configure text view
        textView.delegate = context.coordinator
        textView.font = font
        textView.isEditable = isEditable
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: scrollView.contentSize.width, height: CGFloat.greatestFiniteMagnitude)
        
        // Configure scroll view
        scrollView.documentView = textView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true
        scrollView.borderType = .noBorder
        scrollView.autohidesScrollers = false
        
        DispatchQueue.main.async {
            textView.window?.makeFirstResponder(textView)
        }
        
        // Set initial text
        textView.string = text
        
        // Store references in coordinator
        context.coordinator.attach(textView: textView)
        context.coordinator.scrollView = scrollView
        
        return scrollView
    }
    
    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = context.coordinator.textView else { return }
        
        // Update text if it differs from SwiftUI state
        if textView.string != text {
            // Only update when not in an active user typing session
            if !context.coordinator.isProgrammaticUpdate {
                context.coordinator.isProgrammaticUpdate = true
                
                // Store current selection
                let selectedRange = textView.selectedRange()
                
                // Update text
                textView.string = text
                
                // Restore selection if valid (use UTF-16 length for NSRange correctness)
                let utf16Length = textView.string.utf16.count
                if selectedRange.location <= utf16Length {
                    let safeLocation = min(selectedRange.location, utf16Length)
                    let safeEnd = min(selectedRange.location + selectedRange.length, utf16Length)
                    let newRange = NSRange(location: safeLocation, length: max(0, safeEnd - safeLocation))
                    textView.setSelectedRange(newRange)
                }
                
                // Reset the flag after a brief delay
                DispatchQueue.main.async {
                    context.coordinator.isProgrammaticUpdate = false
                }
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, NSTextViewDelegate, EditorProxy {
        let parent: NSTextViewWrapper
        weak var textView: NSTextView?
        weak var scrollView: NSScrollView?
        var isEditingText: Bool = false
        var isProgrammaticUpdate: Bool = false

        init(_ parent: NSTextViewWrapper) {
            self.parent = parent
        }

        // MARK: - NSTextViewDelegate
        func textDidBeginEditing(_ notification: Notification) {
            isEditingText = true
        }

        func textDidEndEditing(_ notification: Notification) {
            isEditingText = false
        }
        
        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            // Don't update parent binding during programmatic updates to avoid conflicts
            if !isProgrammaticUpdate {
                parent.text = tv.string
                parent.onTextChange?(tv.string)
            }
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            // treat selection change as a sign this editor is active
            EditorRegistry.shared.current = self
        }

        // Helper to attach the NSTextView (called from makeNSView)
        func attach(textView: NSTextView) {
            self.textView = textView
            // register as current when created (safe default)
            EditorRegistry.shared.current = self
        }

        deinit {
            if EditorRegistry.shared.current === self {
                EditorRegistry.shared.current = nil
            }
        }

        // Clamp an NSRange to the valid UTF-16 bounds of the given text
        private func clampedRange(_ range: NSRange, for text: String) -> NSRange {
            let length = text.utf16.count
            guard length > 0 else { return NSRange(location: 0, length: 0) }
            let loc = max(0, min(range.location, length))
            let end = max(loc, min(range.location + range.length, length))
            return NSRange(location: loc, length: end - loc)
        }

        // MARK: - EditorProxy
        var text: String {
            textView?.string ?? ""
        }

        func select(range: NSRange) {
            DispatchQueue.main.async { [weak self] in
                guard let tv = self?.textView else { return }
                let r = self?.clampedRange(range, for: tv.string) ?? NSRange(location: 0, length: 0)
                tv.setSelectedRange(r)
                tv.scrollRangeToVisible(r)
                tv.window?.makeFirstResponder(tv)
            }
        }

        func replace(range: NSRange, with replacement: String) {
            DispatchQueue.main.async { [weak self] in
                guard let tv = self?.textView else { return }
                let r = self?.clampedRange(range, for: tv.string) ?? NSRange(location: 0, length: 0)
                if tv.shouldChangeText(in: r, replacementString: replacement) {
                    tv.textStorage?.replaceCharacters(in: r, with: replacement)
                    tv.didChangeText()
                    let insertionLocation = r.location + (replacement as NSString).length
                    let insertionRange = NSRange(location: insertionLocation, length: 0)
                    tv.setSelectedRange(insertionRange)
                    tv.scrollRangeToVisible(insertionRange)
                }
            }
        }

        func setText(_ text: String) {
            DispatchQueue.main.async { [weak self] in
                guard let tv = self?.textView else { return }
                
                // Flag this as a programmatic update
                self?.isProgrammaticUpdate = true
                
                let fullRange = NSRange(location: 0, length: (tv.string as NSString).length)
                if tv.shouldChangeText(in: fullRange, replacementString: text) {
                    tv.textStorage?.replaceCharacters(in: fullRange, with: text)
                    tv.didChangeText()
                    // update parent binding immediately (delegate will also fire)
                    self?.parent.text = text
                    let insertion = NSRange(location: (text as NSString).length, length: 0)
                    tv.setSelectedRange(insertion)
                    tv.scrollRangeToVisible(insertion)
                }
                
                // Reset the flag
                self?.isProgrammaticUpdate = false
            }
        }
    }
}
