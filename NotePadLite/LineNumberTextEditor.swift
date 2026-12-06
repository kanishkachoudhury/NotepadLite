import SwiftUI
import AppKit

struct LineNumberTextEditor: View {
    @Binding var text: String
    var onTextChange: () -> Void

    @State private var proxy = PlainTextEditorProxy()

    private let editorFont = Font.system(size: 14, design: .monospaced)
    private let gutterFont = Font.system(size: 11, design: .monospaced)
    private let lineHeight: CGFloat = 17
    private let topInset: CGFloat = 8

    private var lineCount: Int {
        max(1, text.reduce(into: 1) { count, character in
            if character == "\n" {
                count += 1
            }
        })
    }

    private var gutterWidth: CGFloat {
        let digits = max(2, String(lineCount).count)
        return CGFloat(digits * 12 + 16)
    }

    var body: some View {
        HStack(spacing: 0) {
            gutter
            Divider()
            TextEditor(text: $text)
                .font(editorFont)
                .scrollContentBackground(.hidden)
                .foregroundStyle(Color.primary)
                .padding(.leading, 2)
        }
        .background(Color(NSColor.textBackgroundColor))
        .onAppear {
            configureProxy()
        }
        .onChange(of: text) { _, _ in
            configureProxy()
            onTextChange()
        }
    }

    private var gutter: some View {
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(1...lineCount, id: \.self) { lineNumber in
                Text("\(lineNumber)")
                    .font(gutterFont)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: lineHeight, maxHeight: lineHeight, alignment: .trailing)
            }

            Spacer(minLength: 0)
        }
        .padding(.top, topInset)
        .padding(.horizontal, 8)
        .frame(width: gutterWidth)
        .frame(maxHeight: .infinity, alignment: .topTrailing)
        .background(Color(NSColor.windowBackgroundColor))
        .allowsHitTesting(false)
    }

    private func configureProxy() {
        proxy.configure(
            getText: { text },
            replaceText: { newText in
                text = newText
                onTextChange()
            }
        )
        EditorRegistry.shared.current = proxy
    }
}

@MainActor
final class PlainTextEditorProxy: EditorProxy {
    private var getTextClosure: () -> String = { "" }
    private var replaceTextClosure: (String) -> Void = { _ in }

    var text: String {
        getTextClosure()
    }

    func configure(getText: @escaping () -> String, replaceText: @escaping (String) -> Void) {
        self.getTextClosure = getText
        self.replaceTextClosure = replaceText
    }

    func select(range: NSRange) {
        // TextEditor doesn't expose programmatic selection.
    }

    func replace(range: NSRange, with replacement: String) {
        let source = text as NSString
        let newValue = source.replacingCharacters(in: range, with: replacement)
        replaceTextClosure(newValue)
    }

    func setText(_ text: String) {
        replaceTextClosure(text)
    }
}
