import ServiceManagement
import SwiftUI

struct SettingsView: View {
  @Bindable var space: Workspace
  @Environment(\.colorScheme) var scheme
  private struct Destination: Identifiable {
    let id: Panel
    let name: String
    let symbol: String
  }

  private static let destinations = [
    Destination(id: .general, name: "General", symbol: "gearshape"),
    Destination(id: .settings, name: "Chat", symbol: "bubble.left.and.bubble.right"),
    Destination(id: .api, name: "Local API", symbol: "network"),
  ]
  @State private var hovered: Panel?
  private var accent: Color { scheme == .dark ? .nightBlue : .ocean }

  private var settings: Binding<Configuration> {
    Binding(get: { space.config }, set: { space.apply($0) })
  }
  @State private var port: String
  @State private var context: String
  @State private var tokens: String
  @State private var protocolIndex = 0
  @State private var loginStatus = SMAppService.mainApp.status
  private var loginRegistered: Bool { loginStatus == .enabled || loginStatus == .requiresApproval }
  private var decoding: Binding<DecodingOptions> {
    Binding(
      get: { space.config.decoding ?? DecodingOptions() },
      set: {
        settings.decoding.wrappedValue = $0 == DecodingOptions() ? nil : $0
      })
  }
  @State private var seed: String
  private var seedText: String { seed.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var invalidSeed: Bool {
    decoding.wrappedValue.sampling && !seedText.isEmpty && Int64(seedText) == nil
  }

  init(space: Workspace) {
    self.space = space
    let current = space.config
    _seed = State(initialValue: current.decoding?.seed.map { String($0) } ?? "")
    _port = State(initialValue: String(current.port))
    _context = State(initialValue: String(current.context))
    _tokens = State(initialValue: String(current.maxTokens))
  }

  private var contextRange: ClosedRange<Int> {
    1024...max(1024, min(space.selected?.limit ?? 131072, 131072))
  }

  private func setLogin(_ enabled: Bool) {
    let service = SMAppService.mainApp
    defer { loginStatus = service.status }
    do {
      if enabled { try service.register() } else { try service.unregister() }
      if (service.status == .enabled || service.status == .requiresApproval) != enabled {
        throw Problem(
          "Couldn’t update Login Items. Move Inferrax UI to Applications and try again.")
      }
    } catch { space.error = error.localizedDescription }
  }

  var endpoint: String { space.config.address + (protocolIndex == 0 ? "/v1" : "") }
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
      "curl \(space.config.address)\(path) \\\n  -H 'Content-Type: application/json' \\\n  -d '\(payload)'"
  }

  var body: some View {
    GeometryReader { geometry in
      let compact = geometry.size.width < 760
      HStack(spacing: 0) {
        if !compact {
          sidebar
          Divider()
        }
        PanelLayout {
          EmptyView()
        } primary: {
          if space.panel == .api {
            apiControls(compact: compact)
          } else if space.panel == .general {
            heading("General", compact: compact)
            generalControls
          } else {
            heading("Chat settings", compact: compact)
            chatControls
          }
        } detail: {
          if space.panel == .general {
            loginControls
          } else if space.panel == .api {
            connectionDetails
          } else {
            DecodingControls(options: decoding, seed: $seed, invalidSeed: invalidSeed)
            Divider()
            instructions
          }
        }.id(space.panel)
      }
    }
    .onChange(of: seed) {
      if seedText.isEmpty || Int64(seedText) != nil {
        decoding.seed.wrappedValue = Int64(seedText)
      }
    }
  }

  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 3) {
      Text("Settings").font(.headline).foregroundStyle(Color.detail)
        .padding(.leading, 11).padding(.bottom, 10)
      ForEach(Self.destinations) { destination in
        let selected = space.panel == destination.id
        Button {
          space.panel = destination.id
        } label: {
          HStack(spacing: 10) {
            Image(systemName: destination.symbol)
              .font(.system(size: 15, weight: .medium)).frame(width: 19)
              .foregroundStyle(selected ? accent : Color.detail)
              .accessibilityHidden(true)
            Text(destination.name).fontWeight(selected ? .semibold : .regular)
            Spacer()
          }.padding(.horizontal, 10).frame(height: 34)
            .contentShape(Rectangle())
            .background(
              selected
                ? accent.opacity(scheme == .dark ? 0.2 : 0.12)
                : Color.primary.opacity(hovered == destination.id ? 0.06 : 0),
              in: RoundedRectangle(cornerRadius: 8))
        }.buttonStyle(.plain)
          .accessibilityAddTraits(selected ? .isSelected : [])
          .onHover { inside in hovered = inside ? destination.id : nil }
      }
      Spacer()
    }.padding(.top, 22).padding(.horizontal, 12).frame(width: 176)
      .background(Color(nsColor: .windowBackgroundColor).opacity(0.8))
  }

  @ViewBuilder private func heading(_ title: String, compact: Bool) -> some View {
    let text = Text(title).font(.title2.bold())
    if compact {
      Menu {
        Picker("Settings", selection: $space.panel) {
          ForEach(Self.destinations) { destination in
            Label(destination.name, systemImage: destination.symbol).tag(destination.id)
          }
        }.pickerStyle(.inline)
      } label: {
        HStack(spacing: 8) {
          text
          Image(systemName: "chevron.up.chevron.down")
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
        }.contentShape(Rectangle())
      }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize().help("Switch settings section")
        .accessibilityLabel("Settings section").accessibilityValue(title)
    } else {
      text.accessibilityAddTraits(.isHeader)
    }
  }

  @ViewBuilder var generalControls: some View {
    HStack {
      Text("Appearance").fontWeight(.medium)
      Spacer()
      Picker(
        "Appearance",
        selection: Binding(
          get: { space.config.appearance ?? .system },
          set: { settings.appearance.wrappedValue = $0 == .system ? nil : $0 }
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
            get: { loginRegistered }, set: setLogin
          )
        ).labelsHidden().toggleStyle(.switch)
      }
      Text("Open Inferrax UI quietly in the menu bar when you log in.")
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
    Divider()
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Start API server on launch").font(.headline)
        Spacer()
        Toggle(
          "Start API server on launch",
          isOn: Binding(
            get: { space.config.startServerOnLaunch == true },
            set: { settings.startServerOnLaunch.wrappedValue = $0 ? true : nil }
          )
        ).labelsHidden().toggleStyle(.switch)
          .disabled(space.selected == nil && space.config.startServerOnLaunch != true)
      }
      Text(
        space.selected == nil
          ? "Choose a model in the library to start the local API automatically."
          : "Load the selected model and start the local API when Inferrax UI opens, including at login."
      ).foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
    }
  }

  @ViewBuilder var chatControls: some View {
    VStack(alignment: .leading, spacing: 10) {
      field("Context window", text: $context, value: settings.context, range: contextRange)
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
    field("Maximum reply", text: $tokens, value: settings.maxTokens, range: 1...65536)
    if space.selected?.usesGemma == true {
      Text("Images, messages and replies share the context window.").foregroundStyle(Color.detail)
    } else {
      Text("Thinking and the answer share this limit. Replies fit within the remaining context.")
        .foregroundStyle(Color.detail)
      Toggle("Thinking", isOn: settings.thinking).toggleStyle(.switch)
        .help("Request reasoning from supported models in this chat app.")
    }
    if let model = space.selected, model.supportsDFlash {
      Divider()
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Text("DFlash2 acceleration").fontWeight(.medium)
          Spacer()
          if model.hasBundledDraft || space.draftInstalled {
            Toggle(
              "Enable DFlash2",
              isOn: Binding(
                get: { space.config.useDFlash == true },
                set: { settings.useDFlash.wrappedValue = $0 })
            )
            .labelsHidden().toggleStyle(.switch)
          } else if space.downloading == CatalogModel.draft.id {
            ProgressView(value: space.progress).accessibilityValue(space.progress.percentage).frame(
              width: 110)
            Button("Cancel download") { space.download?.cancel() }
          } else {
            Button("Download 790 MB") { space.install(.draft) }.disabled(space.download != nil)
          }
        }
        Text(
          decoding.wrappedValue.sampling
            ? "DFlash2 is paused for sampled replies. Switch back to Greedy to use it."
            : "The selected model verifies tokens suggested by a smaller draft model. Speed varies by prompt."
        )
        .foregroundStyle(Color.detail)
        if model.hasBundledDraft {
          Text("The draft is included with this model.").foregroundStyle(Color.detail)
        } else {
          Link("RadixArk model and license", destination: CatalogModel.draft.url)
        }
      }
    }
  }

  @ViewBuilder var instructions: some View {
    Text("System instructions").font(.headline)
    TextField(
      "How should the model respond?", text: settings.instructions,
      prompt: Text("How should the model respond?").foregroundColor(.detail), axis: .vertical
    )
    .lineLimit(3...6).textFieldStyle(.plain).padding(12)
    .background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
    Text("These instructions apply to messages sent from this app.").foregroundStyle(Color.detail)
  }

  @ViewBuilder private func apiControls(compact: Bool) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 5) {
        heading("Local API", compact: compact)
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
          space.selected == nil ? "Choose model" : "Start server"
        ) {
          space.start()
        }.buttonStyle(.borderedProminent).disabled(
          space.busy || !(1...65535).contains(Int(port) ?? 0))
      }
    }.controlSize(.large)
    Text(
      space.engine.phase == .external
        ? "Another process owns this server. Disconnecting leaves it running."
        : "Chat starts the server automatically. It stays available when you close the window and stops when you quit Inferrax UI."
    )
    .foregroundStyle(Color.detail).fixedSize(horizontal: false, vertical: true)
    field("Port", text: $port, value: settings.port, range: 1...65535, suffix: "")
  }

  @ViewBuilder var connectionDetails: some View {
    HStack {
      Text("Base URL")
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

  func field(
    _ title: String, text: Binding<String>, value: Binding<Int>,
    range: ClosedRange<Int>, suffix: String = "tokens"
  ) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title).fontWeight(.medium)
        Spacer()
        TextField(title, text: text).labelsHidden().monospacedDigit().multilineTextAlignment(
          .trailing
        )
        .frame(width: 94).textFieldStyle(.roundedBorder)
        if !suffix.isEmpty { Text(suffix).foregroundStyle(Color.detail) }
      }
      if !range.contains(Int(text.wrappedValue) ?? 0) {
        Text(
          "Enter a whole number from \(range.lowerBound) to \(range.upperBound). Still using \(value.wrappedValue)."
        )
        .foregroundStyle(.red)
      }
    }
    .onChange(of: text.wrappedValue) {
      if let number = Int(text.wrappedValue), range.contains(number) { value.wrappedValue = number }
    }
  }
}
