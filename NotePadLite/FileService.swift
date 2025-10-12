import Foundation
import AppKit
import UniformTypeIdentifiers

protocol FileServiceProtocol: Sendable {
    /// Presents an open panel and returns the selected URL (or nil if cancelled).
    func showOpenPanel(allowedContentTypes: [UTType]) -> URL?

    /// Presents a save panel and returns the chosen URL (or nil if cancelled).
    func showSavePanel(suggestedFileName: String, allowedContentTypes: [UTType]) -> URL?

    /// Reads a text file asynchronously.
    func readTextFile(at url: URL) async throws -> String

    /// Writes text to disk asynchronously.
    func writeText(_ text: String, to url: URL) async throws
}

final class FileService: FileServiceProtocol {
    nonisolated static let shared = FileService()
    private init() {}

    // MARK: - Panels (must run on main thread)
    func showOpenPanel(allowedContentTypes: [UTType] = [.plainText]) -> URL? {
        if Thread.isMainThread {
            return runOpenPanel(allowedContentTypes: allowedContentTypes)
        } else {
            var url: URL?
            DispatchQueue.main.sync {
                url = runOpenPanel(allowedContentTypes: allowedContentTypes)
            }
            return url
        }
    }

    private func runOpenPanel(allowedContentTypes: [UTType]) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = allowedContentTypes
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    func showSavePanel(suggestedFileName: String, allowedContentTypes: [UTType] = [.plainText]) -> URL? {
        if Thread.isMainThread {
            return runSavePanel(suggestedFileName: suggestedFileName, allowedContentTypes: allowedContentTypes)
        } else {
            var url: URL?
            DispatchQueue.main.sync {
                url = runSavePanel(suggestedFileName: suggestedFileName, allowedContentTypes: allowedContentTypes)
            }
            return url
        }
    }

    private func runSavePanel(suggestedFileName: String, allowedContentTypes: [UTType]) -> URL? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = allowedContentTypes
        panel.nameFieldStringValue = suggestedFileName
        panel.canCreateDirectories = true
        return panel.runModal() == .OK ? panel.url : nil
    }

    // MARK: - Async File IO
    func readTextFile(at url: URL) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            let accessGranted = url.startAccessingSecurityScopedResource()
            defer {
                if accessGranted {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            return try String(contentsOf: url, encoding: .utf8)
        }.value
    }

    func writeText(_ text: String, to url: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            let accessGranted = url.startAccessingSecurityScopedResource()
            defer {
                if accessGranted {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            try text.write(to: url, atomically: true, encoding: .utf8)
        }.value
    }
}
