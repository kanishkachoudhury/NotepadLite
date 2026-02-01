import SwiftUI
import AppKit
import UniformTypeIdentifiers

@main
struct NotePadLiteApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var docManager = DocumentManager()
    @Environment(\.openWindow) private var openWindow
    
    init() {
        NSWindow.allowsAutomaticWindowTabbing = false
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(docManager)
                .onOpenURL { url in
                    Task {
                        await docManager.openDocument(url: url)
                    }
                }
        }
        .commands {
            // Replace the system File menu items completely
            CommandGroup(replacing: .newItem) {
                // Open
                Button("Open") {
                    Task { @MainActor in
                        let panel = NSOpenPanel()
                        panel.canChooseFiles = true
                        panel.canChooseDirectories = false
                        panel.allowsMultipleSelection = false
                        panel.allowedContentTypes = [.plainText]
                        
                        if panel.runModal() == .OK, let url = panel.url {
                            await docManager.openDocument(url: url)
                        }
                    }
                }
                .keyboardShortcut("o", modifiers: .command)
                
                // Open Recent (last 3 only)
                Menu("Open Recent") {
                    let recent = Array(docManager.recentFiles.prefix(3))
                    if recent.isEmpty {
                        Text("No Recent Documents").disabled(true)
                    } else {
                        ForEach(recent) { recentFile in
                            Button(recentFile.name) {
                                Task { @MainActor in
                                    await docManager.openRecent(recentFile)
                                }
                            }
                        }
                    }
                }
            }
            
            // Add Save commands to the system File menu
            CommandGroup(replacing: .saveItem) {
                // Save
                Button("Save") {
                    Task { await docManager.saveSelected(saveAs: false) }
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(!docManager.canSave)
                
                // Save As…
                Button("Save As…") {
                    Task { await docManager.saveSelected(saveAs: true) }
                }
                .keyboardShortcut("s", modifiers: [.command])
                
                // Revert
                Button("Revert") {
                    Task { await docManager.revertSelected() }
                    //NotificationCenter.default.post(name: .requestRevert, object: nil)
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(!docManager.canRevertSelected)
                
                Divider()
                
                // Close
                Button("✕ Close") {
                    docManager.closeDocument(at: docManager.selectedIndex)
                }
                .keyboardShortcut("w", modifiers: .command)
            }
            
            // ------------ Edit menu (extend system menu, not duplicate) ------------
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Find…") {
                    NotificationCenter.default.post(name: .toggleFindBar, object: nil)
                }
                .keyboardShortcut("f", modifiers: .command)
            }
            
            // ------------ About ------------
            CommandGroup(replacing: .appInfo) {
                Button("About NotePadLite") {
                    openWindow(id: "about")
                }
            }
            
            // Remove unwanted window arrangement items and potential duplicates
            CommandGroup(replacing: .windowArrangement) { 
                EmptyView()
            }
        }
        
        // ------------ About window ------------
        Window("About NotePadLite", id: "about") {
            AboutView()
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
    }
}

