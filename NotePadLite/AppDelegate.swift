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
}
