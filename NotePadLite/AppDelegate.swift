//
//  AppDelegate.swift
//  NotePadLite
//
//  Created by Kanishka Choudhury on 22/09/25.
//

import Cocoa

class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Disable macOS’s own tab bar (View → Show Tab Bar)
        NSWindow.allowsAutomaticWindowTabbing = false
        // Disable macOS "accent popup" and re-enable key repeat
        //UserDefaults.standard.set(false, forKey: "ApplePressAndHoldEnabled")
    }
    
    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        // We get a list of paths from the system
        let urls = filenames.map { URL(fileURLWithPath: $0) }
        
        // We must use Task to bridge to the @MainActor DocumentManager
        Task { @MainActor in
            // We look for the docManager instance.
            // Note: Make sure your DocumentManager is accessible or use a singleton.
            for url in urls {
                // This calls your existing logic to add a tab
                NotificationCenter.default.post(name: NSNotification.Name("openExternalFile"), object: url)
            }
        }
        // Tell the system we handled the files
        sender.reply(toOpenOrPrint: .success)
    }
    
    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            for url in urls {
                NotificationCenter.default.post(name: NSNotification.Name("openExternalFile"), object: url)
            }
        }
    }
}
