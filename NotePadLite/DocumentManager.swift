import Foundation
import SwiftUI
import Combine
import UniformTypeIdentifiers

enum SaveError: Error {
    case cancelled
    case failed(String)
}

struct RecentFile: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    let name: String
    let bookmark: Data
}

@MainActor
final class DocumentManager: ObservableObject {
    @Published var documents: [Document] = []
    @Published var selectedIndex: Int = 0
    @Published var lastError: String? = nil
    @Published var recentFiles: [RecentFile] = []

    private let fileService: FileServiceProtocol
    private let persistence: PersistenceServiceProtocol

    init(
        fileService: FileServiceProtocol = FileService.shared,
        persistence: PersistenceServiceProtocol = PersistenceService.shared
    ) {
        self.fileService = fileService
        self.persistence = persistence

        // Load session from persistence service (migration handled inside PersistenceService)
        do {
            let result = try persistence.loadSession()
            if result.documents.isEmpty {
                // Start with one untitled document
                self.documents = [Document(title: "Untitled", content: "", fileURL: nil, isDirty: false)]
            } else {
                self.documents = result.documents
            }
            self.recentFiles = result.recentFiles
            self.selectedIndex = min(result.selectedIndex, max(self.documents.count - 1, 0))
        } catch {
            self.documents = [Document(title: "Untitled", content: "", fileURL: nil, isDirty: false)]
            self.selectedIndex = 0
            self.recentFiles = []
            lastError = "Failed to load session: \(error.localizedDescription)"
        }
    }

    // MARK: - Session Management

    func persistSession() {
        let docsToSave = documents.filter {
            // skip empty untitled documents that were never edited
            !($0.title.starts(with: "Untitled") && $0.content.isEmpty && !$0.isDirty)
        }
        let recent = recentFiles
        let sel = selectedIndex

        Task.detached { [docsToSave, recent, sel] in
            do {
                try await self.persistence.saveSession(documents: docsToSave, recentFiles: recent, selectedIndex: sel)
            } catch {
                await MainActor.run {
                    self.lastError = "Failed to save session: \(error.localizedDescription)"
                }
            }
        }
    }

    // MARK: - Helpers

    @MainActor
    func showOpenPanelAndOpen() async {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.plainText] // adjust if you want richer types

        if panel.runModal() == .OK, let url = panel.url {
            await openDocument(url: url)
        }
    }

    var selectedDocument: Document? {
        guard selectedIndex >= 0, selectedIndex < documents.count else { return nil }
        return documents[selectedIndex]
    }

    var hasUnsaved: Bool {
        documents.contains(where: { $0.isDirty })
    }

    var canSave: Bool {
        guard selectedIndex >= 0, selectedIndex < documents.count else { return false }
        return documents[selectedIndex].isDirty
    }

    var canRevertSelected: Bool {
        guard selectedIndex >= 0, selectedIndex < documents.count else { return false }
        let doc = documents[selectedIndex]
        return doc.fileURL != nil && doc.isDirty
    }

    // MARK: - Document actions

    func newDocument() {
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
        
        let doc = Document(title: name, content: "", fileURL: nil, isDirty: false)

        documents.append(doc)
        selectedIndex = documents.count - 1
        persistSession()
    }

    func addRecentFile(_ url: URL) {
        do {
            // Ensure we have an active security scope while creating the bookmark
            let accessGranted = url.startAccessingSecurityScopedResource()
            defer { if accessGranted { url.stopAccessingSecurityScopedResource() } }

            let bookmark = try url.bookmarkData(
                options: .withSecurityScope,
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            let recent = RecentFile(name: url.lastPathComponent, bookmark: bookmark)

            // remove if already exists (dedupe by name)
            recentFiles.removeAll { $0.name == recent.name }
            // prepend
            recentFiles.insert(recent, at: 0)
            // trim to last 3
            if recentFiles.count > 3 {
                recentFiles = Array(recentFiles.prefix(3))
            }

            persistSession()
        } catch {
            print("Failed to create bookmark for recent file: \(error)")
        }
    }

    private func findDocumentIndex(for url: URL) -> Int? {
        return documents.firstIndex { d in
            guard let docURL = d.fileURL else { return false }
            return docURL.standardizedFileURL == url.standardizedFileURL
        }
    }

    // Open a recent file using stored bookmark data
    func openRecent(_ recentFile: RecentFile) async {
        do {
            var isStale = false
            let url = try URL(
                resolvingBookmarkData: recentFile.bookmark,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            // If already open, switch to it
            if let existingIndex = findDocumentIndex(for: url) {
                selectedIndex = existingIndex
                // refresh recents order
                addRecentFile(url)
                return
            }

            var content = ""
            if url.startAccessingSecurityScopedResource() {
                defer { url.stopAccessingSecurityScopedResource() }
                content = try await fileService.readTextFile(at: url)
            } else {
                throw NSError(domain: "OpenError", code: 1, userInfo: [NSLocalizedDescriptionKey: "No access to file URL"])
            }

            // Build Document using the original bookmark so we preserve cross-launch access
            let doc = Document(title: url.lastPathComponent, content: content, bookmarkData: recentFile.bookmark, isDirty: false)
            documents.append(doc)
            selectedIndex = documents.count - 1

        } catch {
            lastError = "Failed to open file: \(error.localizedDescription)"
        }
    }

    // Open a fresh document selected via Open panel
    func openDocument(url: URL) async {
        if let existingIndex = findDocumentIndex(for: url) {
            selectedIndex = existingIndex
            addRecentFile(url)
            return
        }
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer { if accessGranted { url.stopAccessingSecurityScopedResource() } }

        do {
            let content = try await fileService.readTextFile(at: url)
            var doc = Document(title: url.lastPathComponent, content: content, fileURL: url, isDirty: false)
            doc.refreshBookmarkIfNeeded()
            documents.append(doc)
            selectedIndex = documents.count - 1
            addRecentFile(url)
            persistSession()
        } catch {
            lastError = "Failed to open file: \(error.localizedDescription)"
        }
    }

    // MARK: - Saving

    func saveSelected(saveAs: Bool) async {
        guard selectedIndex < documents.count else { return }
        let doc = documents[selectedIndex]
        do {
            try await saveDocument(doc, saveAs: saveAs || doc.fileURL == nil)
        } catch SaveError.cancelled {
            // user cancelled — no-op
        } catch SaveError.failed(let msg) {
            lastError = "Failed to save \(doc.title): \(msg)"
        } catch {
            lastError = "Unexpected error: \(error.localizedDescription)"
        }
    }

    func saveSelected(to url: URL? = nil) async {
        guard selectedIndex < documents.count else { return }
        let doc = documents[selectedIndex]

        let targetURL: URL
        if let explicitURL = url {
            targetURL = explicitURL
        } else if let existingURL = doc.fileURL {
            targetURL = existingURL
        } else {
            lastError = "No file URL provided to save."
            return
        }

        do {
            try await fileService.writeText(doc.content, to: targetURL)

            // Rebuild the saved document using fileURL initializer (it will create/update bookmark)
            var savedDoc = Document(id: doc.id, title: doc.title, content: doc.content, fileURL: targetURL, isDirty: false)
            savedDoc.refreshBookmarkIfNeeded()

            documents[selectedIndex] = savedDoc
            addRecentFile(targetURL)
            persistSession()
        } catch {
            lastError = "Failed to save file: \(error.localizedDescription)"
        }
    }

    func saveAll() async {
        let snapshot = documents
        for doc in snapshot {
            do {
                try await saveDocument(doc, saveAs: doc.fileURL == nil)
            } catch SaveError.cancelled {
                // user skipped this one — leave dirty, don’t quit
            } catch SaveError.failed(let msg) {
                lastError = "Failed to save \(doc.title): \(msg)"
                return // stop here, don’t continue to quit
            } catch {
                lastError = "Unexpected error: \(error.localizedDescription)"
                return
            }
        }
    }

    func closeDocument(at index: Int) {
        guard index >= 0, index < documents.count else { return }
        documents.remove(at: index)

        // Adjust selectedIndex after removal
        if documents.isEmpty {
            documents = [Document(title: "Untitled", content: "", fileURL: nil, isDirty: false)]
            selectedIndex = 0
        } else {
            if selectedIndex >= documents.count {
                selectedIndex = documents.count - 1
            } else if selectedIndex > index {
                selectedIndex -= 1
            }
        }
        persistSession()
    }

    func closeDocument(withId id: UUID) {
        if let index = documents.firstIndex(where: { $0.id == id }) {
            closeDocument(at: index)
        }
    }

    func revertSelected() async {
        guard selectedIndex < documents.count else { return }
        let doc = documents[selectedIndex]

        // Ask confirmation if the document has unsaved changes
        if doc.isDirty {
            let alert = NSAlert()
            alert.messageText = "Revert “\(doc.title)”?"
            alert.informativeText = "All unsaved changes will be lost. This action cannot be undone."
            alert.alertStyle = .warning
            alert.addButton(withTitle: "Revert")
            alert.addButton(withTitle: "Cancel")

            let response = alert.runModal()
            if response != .alertFirstButtonReturn {
                return // user cancelled
            }
        }

        // Case: never saved before
        guard let url = doc.fileURL else {
            lastError = "This document has never been saved, so it can’t be reverted."
            return
        }

        // Try to reload from disk
        do {
            let content = try await fileService.readTextFile(at: url)
            if let idx = documents.firstIndex(where: { $0.id == doc.id }) {
                var revertedDoc = documents[idx]
                revertedDoc.content = content
                revertedDoc.isDirty = false
                revertedDoc.refreshBookmarkIfNeeded()
                documents[idx] = revertedDoc
                selectedIndex = idx
                persistSession()
            } else {
                lastError = "Document was closed before revert could finish."
            }
        } catch {
            lastError = "Failed to revert: \(error.localizedDescription)"
        }
    }

    func saveDocument(_ doc: Document, saveAs: Bool) async throws {
        var targetURL = doc.fileURL

        // If we have no URL or user wants "Save As", show save panel
        if saveAs || targetURL == nil {
            let suggested = doc.title + ".txt"
            let allowed: [UTType] = [.plainText, UTType("net.daringfireball.markdown")!]
            guard let chosen = fileService.showSavePanel(suggestedFileName: suggested, allowedContentTypes: allowed) else {
                throw SaveError.cancelled
            }
            targetURL = chosen
        }

        guard let url = targetURL else { throw SaveError.failed("Invalid file URL") }

        do {
            try await fileService.writeText(doc.content, to: url)
        } catch {
            // If write fails, prompt Save As and try again
            let suggested = doc.title + ".txt"
            let allowed: [UTType] = [.plainText, UTType("net.daringfireball.markdown")!]
            guard let chosen = fileService.showSavePanel(suggestedFileName: suggested, allowedContentTypes: allowed) else {
                throw SaveError.cancelled
            }
            try await fileService.writeText(doc.content, to: chosen)
            targetURL = chosen
        }

        guard let finalURL = targetURL else { throw SaveError.failed("Invalid file URL") }

        addRecentFile(finalURL)

        if let idx = documents.firstIndex(where: { $0.id == doc.id }) {
            documents[idx] = Document(id: doc.id, title: finalURL.lastPathComponent, content: doc.content, fileURL: finalURL, isDirty: false)
            persistSession()
        }
    }
}
