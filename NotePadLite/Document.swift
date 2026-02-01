import Foundation

struct Document: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var content: String
    private var _fileURL: FileURL?    // bookmark-backed storage
    var isDirty: Bool

    // Non-mutating getter — returns the resolved URL if we have bookmark data.
    var fileURL: URL? {
        return _fileURL?.url
    }

    // MARK: - Initializers

    /// Fresh open/save initializer: given a URL, create bookmark data and store it.
    init(id: UUID = UUID(),
         title: String,
         content: String = "",
         fileURL: URL? = nil,
         isDirty: Bool = false) {
        self.id = id
        self.title = title
        self.content = content
        self.isDirty = isDirty
        self._fileURL = nil

        if let url = fileURL {
            // Create bookmark while we temporarily access the scoped resource.
            let accessGranted = url.startAccessingSecurityScopedResource()
            defer { if accessGranted { url.stopAccessingSecurityScopedResource() } }

            do {
                let bookmarkData = try url.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                self._fileURL = FileURL(url: url, bookmarkData: bookmarkData)
            } catch {
                print("Document.init(fileURL:): Failed to create bookmark: \(error)")
                // Even if bookmark creation fails, store the URL without bookmark data
                // This ensures the path still shows up in the UI
                self._fileURL = FileURL(url: url, bookmarkData: Data())
            }
        }
    }

    /// Restore from existing bookmark data (used by "Open Recent" / session restore).
    init(id: UUID = UUID(),
         title: String,
         content: String = "",
         bookmarkData: Data?,
         isDirty: Bool = false) {
        self.id = id
        self.title = title
        self.content = content
        self.isDirty = isDirty
        self._fileURL = nil

        if let data = bookmarkData {
            var isStale = false
            do {
                let resolved = try URL(
                    resolvingBookmarkData: data,
                    options: [.withSecurityScope],
                    relativeTo: nil,
                    bookmarkDataIsStale: &isStale
                )
                self._fileURL = FileURL(url: resolved, bookmarkData: data)
            } catch {
                print("Document.init(bookmarkData:): Failed to resolve bookmark: \(error)")
                self._fileURL = nil
            }
        }
    }

    // MARK: - Bookmark maintenance

    /// Refresh bookmark if the stored bookmark is stale (call this when you want to ensure the bookmark is fresh).
    mutating func refreshBookmarkIfNeeded() {
        guard let stored = _fileURL else { return }

        var isStale = false
        do {
            // Resolve first (no startAccessing here)
            let resolved = try URL(
                resolvingBookmarkData: stored.bookmarkData,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )

            if isStale {
                // Refresh bookmark while we access resource
                let accessGranted = resolved.startAccessingSecurityScopedResource()
                defer { if accessGranted { resolved.stopAccessingSecurityScopedResource() } }

                let newBookmark = try resolved.bookmarkData(
                    options: .withSecurityScope,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                self._fileURL = FileURL(url: resolved, bookmarkData: newBookmark)
            }
        } catch {
            print("refreshBookmarkIfNeeded: failed: \(error)")
            // leave _fileURL as-is (nil or old)
        }
    }

    /// Helper to temporarily access the underlying URL safely.
    /// Returns nil if there's no fileURL or access could not be granted.
    func withSecurityScopedURL<T>(_ block: (URL) throws -> T) rethrows -> T? {
        guard let url = self.fileURL else { return nil }
        let accessGranted = url.startAccessingSecurityScopedResource()
        defer { if accessGranted { url.stopAccessingSecurityScopedResource() } }
        return try block(url)
    }
}

private struct FileURL: Codable, Equatable {
    let url: URL
    let bookmarkData: Data
}
