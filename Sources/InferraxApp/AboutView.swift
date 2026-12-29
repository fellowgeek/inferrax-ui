import SwiftUI

struct AboutView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var showLicenses = false
  private var version: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
      ?? "Development"
  }

  private var engineVersion: String? {
    guard let url = Bundle.main.url(forResource: "InferraxVersion", withExtension: "txt") else {
      return nil
    }
    return try? String(contentsOf: url, encoding: .utf8).trimmingCharacters(
      in: .whitespacesAndNewlines)
  }

  var body: some View {
    VStack(spacing: 8) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
      Text("Inferrax UI").font(.system(size: 24, weight: .semibold))
      Text("By Erfan Reed").font(.title3)
      Text("Version \(version)").foregroundStyle(Color.detail)
      Divider().padding(.vertical, 10)
      if let engineVersion {
        Text("Bundled Inferrax \(engineVersion)").fontWeight(.medium).textSelection(.enabled)
      }
      Text("Inferrax engine and logo by Erfan Zare Chavoshi")
        .foregroundStyle(Color.detail).multilineTextAlignment(.center)
      Link(
        "View Inferrax on GitHub ↗",
        destination: URL(string: "https://github.com/erfanzar/inferrax")!)
      HStack {
        Button("Licenses") { showLicenses = true }
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
      }.padding(.top, 20)
    }.padding(24).frame(width: 370)
      .sheet(isPresented: $showLicenses) { LicenseView() }
  }
}

private struct LicenseView: View {
  @Environment(\.dismiss) private var dismiss
  @State private var notices = false

  var body: some View {
    VStack(spacing: 16) {
      Picker("Licenses", selection: $notices) {
        Text("Inferrax UI").tag(false)
        Text("Third-party notices").tag(true)
      }.labelsHidden().pickerStyle(.segmented).fixedSize()
      LicenseText(filename: notices ? "ThirdPartyNotices.txt" : "LICENSE")
        .id(notices)
      Button("Close") { dismiss() }.keyboardShortcut(.defaultAction)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }.padding(20).frame(width: 580, height: 440)
  }
}

// Let AppKit lay out the long notices document as the user scrolls.
private struct LicenseText: NSViewRepresentable {
  let filename: String

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    guard let view = scroll.documentView as? NSTextView else { return scroll }
    view.isEditable = false
    view.font = .systemFont(ofSize: 13)
    view.textContainerInset = NSSize(width: 10, height: 10)
    var file = Bundle.main.url(forResource: filename, withExtension: nil)
    #if SWIFT_PACKAGE
      if file == nil && filename == "LICENSE" {
        file = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
          .deletingLastPathComponent().deletingLastPathComponent().appending(path: filename)
      }
    #endif
    view.string =
      file.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
      ?? "\(filename) is unavailable in this build. Open the packaged app to view the bundled licenses."
    return scroll
  }

  func updateNSView(_ nsView: NSScrollView, context: Context) {}
}
