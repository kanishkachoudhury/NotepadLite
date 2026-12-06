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
            VStack(spacing: 0) {
                TabBar(
                    documents: $docManager.documents,
                    selectedIndex: $docManager.selectedIndex,
                    plusHovered: $plusHovered,
                    onNewDocument: { docManager.newDocument() },
                    onCloseRequest: { index in
                        guard docManager.documents.indices.contains(index) else { return }
                        if docManager.documents[index].isDirty {
                            tabToClose = index
                            showCloseAlert = true
                        } else {
                            docManager.closeDocument(at: index)
                        }
                    }
                )
                if findManager.show {
                    FindReplaceBar(manager: findManager)
                    Divider()
                }
            }

            editorContent
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(NSColor.textBackgroundColor))

            StatusBar(docManager: docManager)
        }
        .onChange(of: docManager.selectedIndex) { _, _ in
            findManager.updateMatches()
        }
        .background(Color(NSColor.textBackgroundColor))
    }

    @ViewBuilder
    private var editorContent: some View {
        let currentIndex = docManager.selectedIndex
        if docManager.documents.indices.contains(currentIndex) {
            let document = docManager.documents[currentIndex]
            let contentBinding = Binding<String>(
                get: {
                    docManager.documents.first(where: { $0.id == document.id })?.content ?? document.content
                },
                set: { newValue in
                    guard let liveIndex = docManager.documents.firstIndex(where: { $0.id == document.id }) else {
                        return
                    }
                    docManager.documents[liveIndex].content = newValue
                }
            )
            LineNumberTextEditor(text: contentBinding) {
                guard let liveIndex = docManager.documents.firstIndex(where: { $0.id == document.id }) else {
                    return
                }
                docManager.documents[liveIndex].isDirty = true
                docManager.persistSession()
                findManager.updateMatches()
            }
            .id(document.id)
        } else {
            Color(NSColor.textBackgroundColor)
        }
    }
    
    @ViewBuilder
    private var closeTabAlertButtons: some View {
        Button("Cancel", role: .cancel) {}
        Button("Don't Save", role: .destructive) {
            if let index = tabToClose, docManager.documents.indices.contains(index) {
                docManager.closeDocument(at: index)
            }
        }
        Button("Save") {
            if let index = tabToClose, docManager.documents.indices.contains(index) {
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

    let onNewDocument: () -> Void
    let onCloseRequest: (Int) -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(NSColor.windowBackgroundColor)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(documents.indices, id: \.self) { index in
                            let doc = documents[index]
                            TabItemView(
                                title: doc.title + (doc.isDirty ? " •" : ""),
                                isSelected: selectedIndex == index,
                                onTap: { selectedIndex = index },
                                onClose: { onCloseRequest(index) }
                            )
                            .id(index)
                        }

                        Button(action: addDocument) {
                            Image(systemName: "plus")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(plusHovered ? Color(NSColor.controlAccentColor).opacity(0.14) : Color(NSColor.controlBackgroundColor))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color(NSColor.separatorColor), lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .onHover { hovering in plusHovered = hovering }

                        Color.clear
                            .frame(width: 12, height: 1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                }
                .onAppear {
                    proxy.scrollTo(selectedIndex, anchor: .center)
                }
                .onChange(of: selectedIndex) { _, newIndex in
                    withAnimation(.easeOut(duration: 0.15)) {
                        proxy.scrollTo(newIndex, anchor: .center)
                    }
                }
            }
            Divider()
        }
        .frame(maxWidth: .infinity, minHeight: 42, maxHeight: 42, alignment: .leading)
    }

    private func addDocument() {
        onNewDocument()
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

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .imageScale(.small)
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.plain)
            .foregroundColor(isSelected ? .white : .secondary)
            .opacity(isHovered || isSelected ? 1 : 0.45)
            .padding(.trailing, 8)
            .focusable(false)
        }
        .frame(minWidth: 80, maxWidth: 200, alignment: .leading)
        .fixedSize(horizontal: true, vertical: false)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor : Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor : Color(NSColor.separatorColor), lineWidth: 1)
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
