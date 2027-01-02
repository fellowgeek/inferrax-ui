import SwiftUI

extension Double {
  var percentage: String { formatted(.percent.precision(.fractionLength(1))) }
}

/// Limit window gestures to the space between the toolbar buttons.
struct TitleBarDragArea: NSViewRepresentable {
  final class DragView: NSView {
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
      guard let window, !window.styleMask.contains(.fullScreen) else { return }
      if event.clickCount == 2 {
        window.zoom(nil)
      } else {
        window.performDrag(with: event)
      }
    }
  }

  func makeNSView(context: Context) -> DragView { DragView() }
  func updateNSView(_ nsView: DragView, context: Context) {}
}

private struct ControlGlyph: View {
  let symbol: String
  var selected = false
  var hovered = false

  var body: some View {
    Image(systemName: symbol)
      .resizable().scaledToFit().fontWeight(.medium)
      .frame(width: 17, height: 17)
      .frame(width: 32, height: 32)
      .foregroundStyle(selected ? Color.accentColor : Color.primary.opacity(0.78))
      .background(
        Color.primary.opacity(selected ? 0.09 : hovered ? 0.06 : 0),
        in: RoundedRectangle(cornerRadius: 9)
      )
      .contentShape(Rectangle())
  }
}

struct IconButton: View {
  let title: String
  let symbol: String
  var selected = false
  let action: () -> Void
  @State private var hovered = false

  var body: some View {
    Button(action: action) {
      ControlGlyph(symbol: symbol, selected: selected, hovered: hovered)
    }.buttonStyle(.plain).help(title).accessibilityLabel(title)
      .onHover { hovered = $0 }
  }
}

struct Shell: View {
  @Bindable var space: Workspace
  @Environment(\.colorScheme) var scheme
  var dark: Bool { scheme == .dark }

  var body: some View {
    VStack(spacing: 0) {
      // Keep the transcript's scroll view from intercepting title bar clicks.
      header
        .background(dark ? Color(white: 0.12) : Color.white)
        .overlay(alignment: .bottom) { Divider().opacity(0.55) }
        .zIndex(1)
      if let error = space.error ?? space.engine.failure {
        HStack(alignment: .top) {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
          Text(error).textSelection(.enabled).lineLimit(4)
          Spacer()
          Button("Dismiss") {
            space.error = nil
            space.engine.failure = nil
          }
        }.padding(12).background(.orange.opacity(0.09))
      }
      Group {
        switch space.panel {
        case .chat: ChatView(space: space)
        case .telemetry: TelemetryView(space: space)
        case .models: ModelsView(space: space)
        case .general, .settings, .api: SettingsView(space: space)
        }
      }
      .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
      .clipped()
      .contentShape(Rectangle())
      footer
    }
    .background {
      LinearGradient(
        colors: dark
          ? [Color(white: 0.12), Color(red: 0.09, green: 0.105, blue: 0.14)]
          : [.white, Color(red: 0.962, green: 0.972, blue: 0.995)], startPoint: .top,
        endPoint: .bottom)
    }
    .onChange(of: space.config.appearance, initial: true) { _, preference in
      switch preference ?? .system {
      case .system: NSApp.appearance = nil
      case .light: NSApp.appearance = NSAppearance(named: .aqua)
      case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
      }
    }
    .sheet(isPresented: $space.showAbout) { AboutView() }
    .tint(dark ? .nightBlue : .ocean)
  }

  @State private var menuHovered = false

  var header: some View {
    HStack(spacing: 5) {
      Spacer().frame(width: 91)
      if space.panel != .chat {
        Button {
          space.panel = .chat
        } label: {
          Label("Back to chat", systemImage: "chevron.left")
        }
        .buttonStyle(.plain).fontWeight(.medium)
      } else {
        IconButton(
          title: "Chat history", symbol: "clock.arrow.circlepath", selected: space.historyOpen
        ) {
          space.historyOpen.toggle()
        }.popover(isPresented: $space.historyOpen, arrowEdge: .bottom) { HistoryView(space: space) }
        IconButton(title: "New chat (⌘N)", symbol: "square.and.pencil") { space.open() }.disabled(
          space.busy)
      }
      TitleBarDragArea().frame(maxWidth: .infinity, maxHeight: .infinity)
      IconButton(
        title: "Telemetry", symbol: "waveform.path.ecg", selected: space.panel == .telemetry
      ) {
        space.panel = space.panel == .telemetry ? .chat : .telemetry
      }.accessibilityAddTraits(space.panel == .telemetry ? .isSelected : [])
      IconButton(
        title: "Model library", symbol: "square.stack.3d.up", selected: space.panel == .models
      ) {
        space.panel = space.panel == .models ? .chat : .models
      }
      IconButton(
        title: "Settings (⌘,)", symbol: "gearshape",
        selected: [.general, .settings, .api].contains(space.panel)
      ) {
        space.panel = [.general, .settings, .api].contains(space.panel) ? .chat : .settings
      }
      Menu {
        Button("About Inferrax UI") { space.showAbout = true }
        Button("Local API") { space.panel = .api }
        Button("Quit Inferrax UI") { NSApp.terminate(nil) }
      } label: {
        ControlGlyph(symbol: "ellipsis.circle", hovered: menuHovered)
      }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden)
        .fixedSize().help("More options").accessibilityLabel("More options")
        .onHover { menuHovered = $0 }
    }
    .padding(.trailing, 15).frame(height: 49)
    .overlay {
      HStack(spacing: 7) {
        Monogram().fill(dark ? Color.nightBlue : .ocean).frame(width: 19, height: 17)
        Text("Inferrax UI").font(.system(size: 16, weight: .semibold)).tracking(-0.45)
      }.allowsHitTesting(false)
    }
  }

  var footer: some View {
    HStack(spacing: 7) {
      Button {
        space.panel = space.panel == .api ? .chat : .api
      } label: {
        HStack(spacing: 7) {
          Circle().fill(
            space.engine.ready
              ? Color.green : space.engine.phase == .starting ? .orange : .secondary.opacity(0.65)
          ).frame(width: 7, height: 7)
          Text("Local API").fontWeight(.medium)
          Text(space.engine.phase.rawValue)
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 9))
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).help("Configure local API on port \(String(space.config.port))")
      if space.panel == .chat, let latest = space.conversation.messages.last,
        latest.role == "assistant", let speed = latest.tokensPerSecond
      {
        Divider().frame(height: 13).padding(.horizontal, 4)
        HStack(spacing: 5) {
          Image(systemName: "speedometer").accessibilityHidden(true)
          TokenRate(speed: speed, estimated: latest.tokens == nil)
        }.fixedSize()
      }
      Spacer()
      if let name = space.downloading {
        Button {
          space.panel = name == CatalogModel.draft.id ? .settings : .models
        } label: {
          Label("\(name)  \(space.progress.percentage)", systemImage: "arrow.down.circle")
            .lineLimit(1).truncationMode(.middle)
        }.buttonStyle(.plain)
      } else if space.panel != .telemetry, let memory = space.engine.memory,
        memory.phys_footprint_bytes > 0
      {
        let bytes = memory.phys_footprint_bytes
        let mode =
          space.panel == .chat && space.config.decoding?.sampling == true
            && space.engine.supportsSampling
          ? "Sampling"
          : (space.engine.speculative?.enabled == true
            ? (space.engine.speculative?.format?.hasPrefix("mtp") == true ? "MTP" : "DFlash2") : "Standard")
        HStack(spacing: 6) {
          if mode != "Standard" { Text(mode).fontWeight(.medium) }
          Image(systemName: "memorychip")
          Text(
            "\((Double(bytes) / 1_073_741_824).formatted(.number.precision(.fractionLength(2)))) GiB"
          )
          .monospacedDigit()
        }.fixedSize()
          .help("Inferrax engine physical memory footprint · \(mode) decoding")
          .accessibilityLabel(
            "Engine memory \(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .memory)), \(mode) decoding"
          )
      } else {
        Label("On this Mac", systemImage: "lock").help("Chats and inference stay on this Mac.")
      }
    }.font(.system(size: 12)).foregroundStyle(Color.detail)
      .padding(.horizontal, 22).frame(height: 43)
  }
}

struct HistoryView: View {
  @Bindable var space: Workspace
  @State private var search = ""
  @State private var deleting: Conversation?
  @State private var confirmingDeleteAll = false
  @State private var timestamps: [UUID: String] = [:]
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Chat history").font(.headline)
        Spacer()
        if !space.history.isEmpty {
          Button("Delete All…", role: .destructive) { confirmingDeleteAll = true }
            .disabled(space.busy)
        }
      }
      TextField("Search chats", text: $search).textFieldStyle(.roundedBorder)
      let chats = space.history.filter { chat in
        search.isEmpty
          || chat.messages.contains { $0.content.localizedCaseInsensitiveContains(search) }
      }
      if chats.isEmpty {
        Text(search.isEmpty ? "Your conversations will appear here." : "No matching chats.")
          .foregroundStyle(Color.detail).padding(.vertical)
      } else {
        ScrollView {
          LazyVStack(spacing: 8) {
            ForEach(chats) { chat in
              HStack {
                Button {
                  space.open(chat)
                } label: {
                  VStack(alignment: .leading, spacing: 3) {
                    Text(chat.title).lineLimit(1)
                    Text(timestamps[chat.id] ?? "Now").font(.caption).foregroundStyle(
                      Color.detail)
                  }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
                IconButton(title: "Delete chat", symbol: "trash") { deleting = chat }
              }.disabled(space.busy)
            }
          }
        }.frame(height: 240)
      }
    }.padding(16).frame(width: 300)
      .onAppear {
        let now = Date()
        let formatter = RelativeDateTimeFormatter()
        formatter.dateTimeStyle = .named
        timestamps = space.history.reduce(into: [:]) { labels, chat in
          labels[chat.id] = formatter.localizedString(for: chat.updated, relativeTo: now)
        }
      }
      .confirmationDialog(
        "Delete all chats?", isPresented: $confirmingDeleteAll, titleVisibility: .visible
      ) {
        Button("Delete All", role: .destructive) { space.removeAllChats() }
      } message: {
        Text(
          "All saved conversations, including those outside the search results, will be permanently deleted."
        )
      }
      .confirmationDialog(
        "Delete this chat?",
        isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
        titleVisibility: .visible, presenting: deleting
      ) { chat in
        Button("Delete", role: .destructive) { space.remove(chat) }
      }
  }
}
