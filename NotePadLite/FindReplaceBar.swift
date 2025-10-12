//
//  FindReplaceBar.swift
//  NotePadLite
//
//  Created by Kanishka Choudhury on 28/09/25.
//

import SwiftUI

struct FindReplaceBar: View {
    @ObservedObject var manager: FindReplaceManager

    var body: some View {
        HStack(spacing: 8) {
            TextField("Find", text: $manager.findText)
                .frame(width: 180)
            TextField("Replace", text: $manager.replaceText)
                .frame(width: 180)
            Button("Previous") { manager.goToPrevious() }
            Button("Next") { manager.goToNext() }
            Divider().frame(height: 20)
            Button("Replace") { manager.replaceCurrent() }
            Button("Replace All") { manager.replaceAll() }
            Spacer()
            // show match count
            Text(matchSummary)
                .font(.caption)
                .foregroundColor(.secondary)
            Button(action: { manager.show = false }) {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(PlainButtonStyle())
            .help("Close")
        }
        .padding(6)
        .background(Color(NSColor.windowBackgroundColor))
    }

    private var matchSummary: String {
        if manager.findText.isEmpty { return "" }
        if manager.matches.isEmpty { return "No matches" }
        let idx = manager.currentIndex >= 0 ? manager.currentIndex + 1 : 0
        return "\(idx) of \(manager.matches.count)"
    }
}
