import SwiftUI

struct AboutView: View {
    var body: some View {
        VStack(spacing: 12) {
            // App icon (replace with your own asset if you want)
            Image(systemName: "note.text")
                .resizable()
                .scaledToFit()
                .frame(width: 64, height: 64)
                .padding(.bottom, 4)

            Text("NotePadLite")
                .font(.title2)
                .fontWeight(.bold)

            // Read version/build from Info.plist
            if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
               let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String {
                Text("Version \(version) (\(build))")
                    .font(.subheadline)
            }

            Divider().padding(.vertical, 8)

            Text("A lightweight, SwiftUI-powered notepad app.\nBuilt for speed and simplicity.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            Spacer(minLength: 8)

            Button("OK") {
                // Close the About window
                if let window = NSApp.keyWindow {
                    window.close()
                }
            }
            .keyboardShortcut(.defaultAction)
        }
        .padding(20)
        .frame(width: 320, height: 240)
    }
}
