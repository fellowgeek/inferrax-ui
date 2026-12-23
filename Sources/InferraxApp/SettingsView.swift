import ServiceManagement
import SwiftUI

struct SettingsView: View {
  @Bindable var space: Workspace
  @Environment(\.colorScheme) var scheme
  let api: Bool
  @State private var value: Configuration
  @State private var port: String
  @State private var context: String
  @State private var tokens: String
  @State private var protocolIndex = 0
  @State private var loginStatus = SMAppService.mainApp.status
  @State private var pendingLogin: Bool?
  private var loginRegistered: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }
  @State private var decoding: DecodingOptions
  @State private var seed: String
  private var seedText: String { seed.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var invalidSeed: Bool { decoding.sampling && !seedText.isEmpty && Int64(seedText) == nil }

  init(space: Workspace, api: Bool) {
    self.space = space
    self.api = api
    let current = space.config
    _value = State(initialValue: current)
    _decoding = State(initialValue: current.decoding ?? DecodingOptions())
    _seed = State(initialValue: current.decoding?.seed.map { String($0) } ?? "")
    _port = State(initialValue: String(current.port))
    _context = State(initialValue: String(current.context))
    _tokens = State(initialValue: String(current.maxTokens))
  }

  var proposed: Configuration {
    var next = value
    var options = decoding
    options.seed = Int64(seedText)
    next.decoding = options == DecodingOptions() ? nil : options
    next.port = Int(port) ?? 0
    next.context = Int(context) ?? 0
    next.maxTokens = Int(tokens) ?? 0
    return next
  }
  var changed: Bool { proposed != space.config || pendingLogin != nil }

  private func saveChanges() -> Bool {
    guard changed else { return true }
    guard !invalidSeed, !space.busy else { return false }
    do {
      try proposed.validate(space.selected)
      if let enabled = pendingLogin {
        let service = SMAppService.mainApp
        if enabled && service.status != .enabled && service.status != .requiresApproval {
          try service.register()
        } else if !enabled && (service.status == .enabled || service.status == .requiresApproval) {
          try service.unregister()
        }
        loginStatus = service.status
        guard loginRegistered == enabled else {
          throw Problem(
            "Couldn’t update Login Items. Move Inferrax UI to Applications and try again.")
        }
        pendingLogin = nil
      }
      space.apply(proposed)
      if loginStatus == .requiresApproval && space.panel == .general {
        return false
      }
      return space.config == proposed
    } catch {
      loginStatus = SMAppService.mainApp.status
      space.error = error.localizedDescription
      return false
    }
  }
  var restart: Bool {
    space.engine.ready
      && (proposed.context != space.config.context || proposed.port != space.config.port
        || proposed.useDFlash != space.config.useDFlash)
  }
  var previewAddress: String {
    (1...65535).contains(proposed.port) ? proposed.address : space.config.address
  }
  var endpoint: String { previewAddress + (protocolIndex == 0 ? "/v1" : "") }
  var example: String {
    guard let model = space.selected else { return "" }
    let body: [String: Any] = [
      "model": model.name, "max_tokens": 256, "messages": [["role": "user", "content": "Hello"]],
    ]
    let json =
      (try? JSONSerialization.data(
        withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])) ?? Data()
    let payload = String(decoding: json, as: UTF8.self).replacingOccurrences(of: "'", with: "'\\''")
    let path = protocolIndex == 0 ? "/v1/chat/completions" : "/v1/messages"
    return
      "curl \(previewAddress)\(path) \\\n  -H 'Content-Type: application/json' \\\n  -d '\(payload)'"
  }

  var body: some View {
    VStack(spacing: 12) {
      Picker("Settings", selection: $space.panel) {
        Text("General").tag(Panel.general)
        Text("Chat").tag(Panel.settings)
        Text("Local API").tag(Panel.api)
      }.pickerStyle(.segmented).labelsHidden().frame(width: 305)
      PanelLayout {
        EmptyView()
      } primary: {
        if space.panel == .general {
          generalControls
        } else if api {
          apiControls
        } else {
          chatControls
        }
      } detail: {
        if space.panel == .general {
          loginControls
        } else if api {
          connectionDetails
        } else {
          DecodingControls(options: $decoding, seed: $seed, invalidSeed: invalidSeed)
          Divider()
          instructions
        }
      }
      HStack {
        if invalidSeed && space.panel != .settings {
          Button("Fix seed in Chat") { space.panel = .settings }
        } else if restart {
          Text(
            space.engine.phase == .external
              ? "Connects to the new configuration." : "Restarts the local server."
          ).foregroundStyle(Color.detail)
        }
        Spacer()
        Button("Cancel") { space.panel = .chat }.keyboardShortcut(.cancelAction)
        Button(restart ? "Apply & reconnect" : "Done") {
          if saveChanges() { space.panel = .chat }
        }.buttonStyle(.borderedProminent).disabled(invalidSeed || (space.busy && changed))
      }.padding(.horizontal, 28).controlSize(.large)
    }
  }

  @ViewBuilder var generalControls: some View {
    Text("General").font(.title2.bold())
    HStack {
      Text("Appearance").fontWeight(.medium)
      Spacer()
      Picker(
        "Appearance",
        selection: Binding(
          get: { value.appearance ?? .system },
          set: { value.appearance = $0 == .system ? nil : $0 }
        )
      ) {
        ForEach(AppAppearance.allCases, id: \.self) { appearance in
          Text(appearance.rawValue).tag(appearance)
        }
      }.labelsHidden().pickerStyle(.segmented).fixedSize()
    }
    Text(
      "System follows your Mac’s appearance. Choose Light or Dark to override it for Inferrax UI."
    )
    .foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
    Button("About Inferrax UI") { space.showAbout = true }
  }

  @ViewBuilder var loginControls: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Launch at login").font(.headline)
        Spacer()
        Toggle(
          "Launch at login",
          isOn: Binding(
            get: { pendingLogin ?? loginRegistered },
            set: { pendingLogin = $0 == loginRegistered ? nil : $0 }
          )
        ).labelsHidden().toggleStyle(.switch)
      }
      Text(
        "Start quietly in the menu bar when you log in. The model loads when you chat or start the local API."
      )
      .foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
      if loginStatus == .requiresApproval {
        Text("Allow Inferrax UI in Login Items to finish setup.").foregroundStyle(.orange)
      }
      Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
    }.onReceive(
      NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
    ) { _ in
      loginStatus = SMAppService.mainApp.status
    }
  }

  @ViewBuilder var chatControls: some View {
    Text("Chat settings").font(.title2.bold())
    VStack(alignment: .leading, spacing: 10) {
      field("Context window", value: $context, suffix: "tokens")
      HStack {
        ForEach([4, 8, 16, 32, 64, 128], id: \.self) { k in
          Button("\(k)K") { context = String(k * 1024) }
            .foregroundStyle(
              context == String(k * 1024)
                ? (scheme == .dark ? Color.nightBlue : .inkBlue) : .primary
            )
            .fontWeight(context == String(k * 1024) ? .bold : .regular)
            .disabled(k * 1024 > (space.selected?.limit ?? 131072))
        }
      }
      Text(
        "Includes your conversation, system instructions and reply. Larger contexts can use more memory."
      ).foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
    }
    Divider()
    field("Maximum reply", value: $tokens, suffix: "tokens")
    Text("Thinking and the final answer share this limit.").foregroundStyle(Color.detail)
    Toggle("Thinking", isOn: $value.thinking).toggleStyle(.switch)
      .help("Request reasoning from supported models in this chat app.")
    if space.selected?.supportsDFlash == true {
      Divider()
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("DFlash2 acceleration").fontWeight(.medium)
          Spacer()
          if space.draftInstalled {
            Toggle(
              "Enable DFlash2",
              isOn: Binding(get: { value.useDFlash == true }, set: { value.useDFlash = $0 })
            )
            .labelsHidden().toggleStyle(.switch)
          } else if space.downloading == CatalogModel.draft.id {
            ProgressView(value: space.progress).frame(width: 110)
            Button("Cancel download") { space.download?.cancel() }
          } else {
            Button("Download 790 MB") { space.install(.draft) }.disabled(space.download != nil)
          }
        }
        Text(
          decoding.sampling
            ? "DFlash2 is paused for sampled replies. Switch back to Greedy to use it."
            : "Qwen4 verifies tokens suggested by a smaller draft model. Speed varies by prompt."
        )
        .foregroundStyle(Color.detail)
        Link("RadixArk model and license", destination: CatalogModel.draft.url)
      }
    }
  }

  @ViewBuilder var instructions: some View {
    Text("System instructions").font(.headline)
    TextField(
      "How should the model respond?", text: $value.instructions,
      prompt: Text("How should the model respond?").foregroundColor(.detail), axis: .vertical
    )
    .lineLimit(3...6).textFieldStyle(.plain).padding(12)
    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
    Text("These instructions apply to messages sent from this app.").foregroundStyle(Color.detail)
  }

  @ViewBuilder var apiControls: some View {
    HStack {
      VStack(alignment: .leading, spacing: 5) {
        Text("Local API").font(.title2.bold())
        Text(space.selected?.name ?? "No model selected").lineLimit(1).truncationMode(.middle)
          .foregroundStyle(Color.detail)
      }
      Spacer()
      if space.engine.ready {
        Button(space.engine.phase == .external ? "Disconnect" : "Stop server") {
          space.engine.stop()
        }
        .disabled(space.busy)
      } else if space.engine.phase == .starting {
        Button("Cancel startup") { space.task?.cancel() }
      } else {
        Button(
          space.selected == nil ? "Choose model" : (changed ? "Apply & start" : "Start server")
        ) {
          if saveChanges() { space.start() }
        }.buttonStyle(.borderedProminent).disabled(space.busy || invalidSeed)
      }
    }.controlSize(.large)
    Text(
      space.engine.phase == .external
        ? "Another process owns this server. Disconnecting leaves it running."
        : "Chat starts the server automatically. It stays available when you close the window and stops when you quit Inferrax UI."
    )
    .foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
    field("Port", value: $port, suffix: "")
  }

  @ViewBuilder var connectionDetails: some View {
    HStack {
      Text(port == String(space.config.port) ? "Base URL" : "Base URL after applying changes")
        .fontWeight(.medium)
      Spacer()
      Picker("Protocol", selection: $protocolIndex) {
        Text("OpenAI").tag(0)
        Text("Anthropic").tag(1)
      }.pickerStyle(.segmented).labelsHidden().frame(width: 204)
    }
    HStack {
      Text(endpoint).monospaced().textSelection(.enabled)
      Spacer()
      CopyButton(text: endpoint)
    }.padding(.horizontal, 12).padding(.vertical, 5).background(
      .primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    Text(
      "Only apps on this Mac can connect. The server requires no API key. If a client needs a value, enter “local”."
    ).foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
    if space.selected != nil {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text("Example request").fontWeight(.medium)
          Spacer()
          CopyButton(text: example)
        }
        Text(example).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
      }.padding(12).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
    }
  }

  func field(_ title: String, value: Binding<String>, suffix: String) -> some View {
    HStack {
      Text(title).fontWeight(.medium)
      Spacer()
      TextField(title, text: value).labelsHidden().monospacedDigit().multilineTextAlignment(
        .trailing
      )
      .frame(width: 94).textFieldStyle(.roundedBorder)
      if !suffix.isEmpty { Text(suffix).foregroundStyle(Color.detail) }
    }
  }
}
