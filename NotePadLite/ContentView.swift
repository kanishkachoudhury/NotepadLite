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
        mainContent
            .modifier(NotificationHandlers(docManager: docManager, 
                                          showRevertAlert: $showRevertAlert, 
                                          showQuitAlert: $showQuitAlert, 
                                          findManager: findManager))
            .modifier(AlertModifiers(docManager: docManager,
                                    showCloseAlert: $showCloseAlert,
                                    showRevertAlert: $showRevertAlert,
                                    showQuitAlert: $showQuitAlert,
                                    tabToClose: $tabToClose,
                                    closeTabAlertButtons: closeTabAlertButtons,
                                    quitAlertButtons: quitAlertButtons))
    }
    
    private var mainContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                let documentsBinding = $docManager.documents
                let selectedIndexBinding = $docManager.selectedIndex
                let plusHoveredBinding = $plusHovered

                // Tab bar extracted to reduce body complexity
                TabBar(
                    documents: documentsBinding,
                    selectedIndex: selectedIndexBinding,
                    plusHovered: plusHoveredBinding,
                    onCloseRequest: { index in
                        if docManager.documents[index].isDirty {
                            tabToClose = index
                            showCloseAlert = true
                        } else {
                            docManager.closeDocument(at: index)
                        }
                    },
                    onPersist: { docManager.persistSession() }
                )

                Divider()

                // Editor
                Group {
                    let currentIndex = docManager.selectedIndex
                    if currentIndex < docManager.documents.count {
                        NSTextViewWrapper(
                            text: $docManager.documents[currentIndex].content,
                            onTextChange: { _ in
                                docManager.documents[currentIndex].isDirty = true
                                docManager.persistSession()
                            }
                        )
                        .id(docManager.documents[currentIndex].id)
                        .padding(8)
                        .frame(minWidth: 600, minHeight: 400)
                    }
                }

                if findManager.show {
                    FindReplaceBar(manager: findManager)
                    Divider()
                }
            }
            StatusBar(docManager: docManager)
        }
    }
    
    @ViewBuilder
    private var closeTabAlertButtons: some View {
        Button("Cancel", role: .cancel) {}
        Button("Don't Save", role: .destructive) {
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
                        docManager.closeDocument(withId: doc.id)
                    } catch SaveError.cancelled {
                        // cancelled → don't close
                    } catch SaveError.failed(let msg) {
                        docManager.lastError = "Failed to save \(doc.title): \(msg)"
                    } catch {
                        docManager.lastError = "Unexpected error: \(error.localizedDescription)"
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private var quitAlertButtons: some View {
        Button("Cancel", role: .cancel) {}
        Button("Don't Save", role: .destructive) { NSApp.terminate(nil) }
        Button("Save All") {
            Task {
                await docManager.saveAll()
                if docManager.lastError == nil {
                    NSApp.terminate(nil)
                }
            }
        }
    }
}

// MARK: - Extracted Subviews
private struct TabBar: View {
    @Binding var documents: [Document]
    @Binding var selectedIndex: Int
    @Binding var plusHovered: Bool

    let onCloseRequest: (Int) -> Void
    let onPersist: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: -1) {
                ForEach(documents.indices, id: \.self) { index in
                    let doc = documents[index]
                    TabItemView(
                        title: doc.title + (doc.isDirty ? " •" : ""),
                        isSelected: selectedIndex == index,
                        onTap: { selectedIndex = index },
                        onClose: { onCloseRequest(index) }
                    )
                }

                Button(action: addDocument) {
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
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
    }

    private func addDocument() {
        let untitledCount = documents.filter { $0.title.starts(with: "Untitled") }.count
        let newTitle = untitledCount == 0 ? "Untitled" : "Untitled \(untitledCount + 1)"
        let newDoc = Document(title: newTitle)
        documents.append(newDoc)
        selectedIndex = documents.count - 1
        onPersist()
    }
}

private struct StatusBar: View {
    let docManager: DocumentManager

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                if let doc = docManager.selectedDocument {
                    Text(doc.fileURL?.path(percentEncoded: false) ?? doc.title)
                        .lineLimit(1)
                        .truncationMode(.head)
                        .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                    if doc.isDirty {
                        Text("✱").foregroundColor(.red)
                    }
                } else {
                    Text("No document")
                        .frame(minWidth: 120, maxWidth: .infinity, alignment: .leading)
                        .layoutPriority(1)
                }
                Spacer()
                if let doc = docManager.selectedDocument {
                    let charCount = doc.content.count
                    let wordCount = doc.content.split { $0.isWhitespace || $0.isNewline }.count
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
        .frame(minWidth: 80, maxWidth: 200, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isSelected ? Color.accentColor : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(isHovered && !isSelected ? Color.gray.opacity(0.35) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onTap()
        }
        .onHover { hovering in isHovered = hovering }
    }
}

// MARK: - Previews
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        ContentView().environmentObject(DocumentManager())
    }
}

// MARK: - View Modifiers
struct NotificationHandlers: ViewModifier {
    let docManager: DocumentManager
    @Binding var showRevertAlert: Bool
    @Binding var showQuitAlert: Bool
    let findManager: FindReplaceManager
    
    func body(content: Content) -> some View {
        content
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
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("openExternalFile"))) { notification in
                if let url = notification.object as? URL {
                    Task {
                        await docManager.openDocument(url: url)
                    }
                }
            }
    }
}

struct AlertModifiers<CloseButtons: View, QuitButtons: View>: ViewModifier {
    let docManager: DocumentManager
    @Binding var showCloseAlert: Bool
    @Binding var showRevertAlert: Bool
    @Binding var showQuitAlert: Bool
    @Binding var tabToClose: Int?
    let closeTabAlertButtons: CloseButtons
    let quitAlertButtons: QuitButtons
    
    func body(content: Content) -> some View {
        content
            .alert("Close Tab?", isPresented: $showCloseAlert) {
                closeTabAlertButtons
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
                quitAlertButtons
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

// MARK: - Notifications
extension Notification.Name {
    static let saveFile = Notification.Name("saveFile")
    static let saveAsFile = Notification.Name("saveAsFile")
    static let openFile = Notification.Name("openFile")
    static let revertFile = Notification.Name("revertFile")
    static let appWillQuit = Notification.Name("appWillQuit")
    static let toggleFindBar = Notification.Name("toggleFindBar")
}

