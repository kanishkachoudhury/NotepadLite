import SwiftUI

struct ContentView: View {
    // Alerts
    @State private var showCloseAlert = false
    @State private var tabToClose: Int? = nil
    @State private var showRevertAlert = false
    @State private var showQuitAlert = false
    @EnvironmentObject var docManager: DocumentManager
    @StateObject private var findManager = FindReplaceManager()
    

    // Hover state for the + button
    @State private var plusHovered: Bool = false

    var body: some View {
        // Make VStack left-aligned so the tab row naturally hugs the left edge
        VStack(alignment: .leading, spacing: 0) {
            // Tab bar: negative spacing removes the tiny gap between rounded tabs
            HStack(spacing: -1) {
                ForEach(docManager.documents.indices, id: \.self) { index in
                    TabItemView(
                        title: docManager.documents[index].title + (docManager.documents[index].isDirty ? " •" : ""),
                        isSelected: docManager.selectedIndex == index,
                        onTap: { docManager.selectedIndex = index },
                        onClose: {
                            if docManager.documents[index].isDirty {
                                tabToClose = index
                                showCloseAlert = true
                            } else {
                                docManager.closeDocument(at: index)
                            }
                        }
                    )
                }

                // + button — sits immediately after the last tab and looks tab-like on hover
                Button(action: {
                    let untitledCount = docManager.documents.filter { $0.title.starts(with: "Untitled") }.count
                    let newTitle = untitledCount == 0 ? "Untitled" : "Untitled \(untitledCount + 1)"
                    let newDoc = Document(title: newTitle)
                    docManager.documents.append(newDoc)
                    docManager.selectedIndex = docManager.documents.count - 1
                    docManager.persistSession()
                }) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(plusHovered ? Color.gray.opacity(0.12) : Color.clear)
                        )
                }
                .buttonStyle(PlainButtonStyle())
                .focusable(false)
                .onHover { hovering in plusHovered = hovering }
            }
            .frame(maxWidth: .infinity, alignment: .leading) // ensure the tabbar spans full width and left-aligns content
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.bar)
            Divider()
            // Text editor
            if docManager.selectedIndex < docManager.documents.count {
                NSTextViewWrapper(
                        text: $docManager.documents[docManager.selectedIndex].content,
                        onTextChange: { _ in
                            docManager.documents[docManager.selectedIndex].isDirty = true
                            docManager.persistSession()
                        }
                    )
                    .id(docManager.documents[docManager.selectedIndex].id)
                    .padding(8)
                    .frame(minWidth: 600, minHeight: 400)
            }
            if findManager.show {
                FindReplaceBar(manager: findManager)
                Divider()
            }
        }
        // Inside ContentView's body, after your editor and tabs:
        VStack(spacing: 0) {
            // ... your existing editor UI ...

            Divider() // thin line above the status bar

            HStack {
                // LEFT SIDE: file info
                if let doc = docManager.selectedDocument {
                    Text(doc.fileURL?.path ?? doc.title)
                        .lineLimit(1)
                        .truncationMode(.head)
                    if doc.isDirty {
                        Text("✱").foregroundColor(.red)
                    }
                } else {
                    Text("No document")
                }

                Spacer()

                // RIGHT SIDE: live counts
                if let doc = docManager.selectedDocument {
                    let charCount = doc.content.count
                    let wordCount = doc.content.split { $0.isWhitespace || $0.isNewline }.count
                    //Text("Line: \(lineCount)")
                    Text("Chars: \(charCount)")
                    Text("Words: \(wordCount)")
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .font(.caption)
            .foregroundColor(.secondary)
            .background(Color(NSColor.windowBackgroundColor))
        }
        // MARK: menu notifications
        .onReceive(NotificationCenter.default.publisher(for: .openFile)) { _ in
            Task { @MainActor in
                await docManager.showOpenPanelAndOpen()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .saveFile)) { _ in
            Task { await docManager.saveSelected(saveAs: false) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .saveAsFile)) { _ in
            Task { await docManager.saveSelected(saveAs: true) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .revertFile)) { _ in
            showRevertAlert = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .appWillQuit)) { _ in
            if docManager.hasUnsaved {
                showQuitAlert = true
            } else {
                NSApp.terminate(nil)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .toggleFindBar)) { _ in
            findManager.show.toggle()
        }
        // MARK: alerts
        .alert("Close Tab?", isPresented: $showCloseAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Don’t Save", role: .destructive) {
                if let index = tabToClose {
                    docManager.closeDocument(at: index)
                }
            }
            Button("Save") {
                if let index = tabToClose {
                    let doc = docManager.documents[index]
                    Task {
                        do {
                            try await docManager.saveDocument(doc, saveAs: false)
                            docManager.closeDocument(withId: doc.id)   // only on success
                            } catch SaveError.cancelled {
                            // cancelled → don’t close
                            } catch SaveError.failed(let msg) {
                                docManager.lastError = "Failed to save \(doc.title): \(msg)"
                                // don’t close
                            } catch {
                                docManager.lastError = "Unexpected error: \(error.localizedDescription)"
                            }
                    }
                }
            }
        } message: {
            Text("This tab has unsaved changes. Save before closing?")
        }
        .alert("Revert Changes?", isPresented: $showRevertAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Revert", role: .destructive) {
                Task { await docManager.revertSelected() }
            }
        } message: {
            Text("All unsaved changes will be lost. Revert to last saved version?")
        }
        .alert("Quit without Saving?", isPresented: $showQuitAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Don’t Save", role: .destructive) { NSApp.terminate(nil) }
            Button("Save All") {
                Task {
                    await docManager.saveAll()
                    if docManager.lastError == nil {
                        NSApp.terminate(nil)
                    }
                }
            }
        } message: {
            Text("You have unsaved changes. Save before quitting?")
        }
        .alert("Error", isPresented: Binding(
            get: { docManager.lastError != nil },
            set: { _ in docManager.lastError = nil }
        )) {
            Button("OK", role: .cancel) { docManager.lastError = nil }
        } message: {
            Text(docManager.lastError ?? "An unknown error occurred.")
        }
    }
}

// MARK: - Tab Item View
struct TabItemView: View {
    let title: String
    let isSelected: Bool
    let onTap: () -> Void
    let onClose: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .lineLimit(1)
                .font(.system(size: 13, weight: .regular))
                .foregroundColor(isSelected ? .white : .primary)
                .padding(.vertical, 6)
                .padding(.leading, 10)

            // unobtrusive close icon; visible on hover or if you want selected visible change condition
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .imageScale(.small)
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(PlainButtonStyle())
            .foregroundColor(isSelected ? .white : .secondary)
            .opacity(isHovered ? 1 : 0)
            .padding(.trailing, 8)
            .focusable(false)
        }
        .frame(minWidth: 80, alignment: .leading) // only a min width so tabs don't balloon
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isHovered && !isSelected ? Color.gray.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .onHover { hovering in isHovered = hovering }
    }
}

// MARK: - Previews
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView().environmentObject(DocumentManager())
    }
}

// MARK: - Notifications
extension Notification.Name {
    static let saveFile = Notification.Name("saveFile")
    static let saveAsFile = Notification.Name("saveAsFile")
    static let openFile = Notification.Name("openFile")
    static let revertFile = Notification.Name("revertFile")
    static let appWillQuit = Notification.Name("appWillQuit")
    static let toggleFindBar = Notification.Name("toggleFindBar")
}

