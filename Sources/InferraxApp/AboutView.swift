import SwiftUI

struct AboutView: View {
  @Environment(\.dismiss) private var dismiss
  private var version: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
      ?? "Development"
  }

  var body: some View {
    VStack(spacing: 8) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
      Text("Inferrax UI").font(.system(size: 24, weight: .semibold))
      Text("By Erfan Reed").font(.title3)
      Text("Version \(version)").foregroundStyle(Color.detail)
      Divider().padding(.vertical, 10)
      Text("Inferrax engine and logo by Erfan Zare Chavoshi")
        .fontWeight(.medium).multilineTextAlignment(.center)
      Link(
        "View Inferrax on GitHub ↗",
        destination: URL(string: "https://github.com/erfanzar/inferrax")!)
      HStack {
        Button("Licenses") {
          if let folder = Bundle.main.resourceURL {
            NSWorkspace.shared.activateFileViewerSelecting([
              folder.appending(path: "LICENSE"), folder.appending(path: "ThirdPartyNotices.txt"),
            ])
          }
        }
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
      }.padding(.top, 20)
    }.padding(24).frame(width: 370)
  }
}
