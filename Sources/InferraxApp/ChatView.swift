import SwiftUI

struct ChatView: View {
  @Bindable var space: Workspace
  @FocusState private var focused: Bool
  @State private var selection: TextSelection?
  @Environment(\.colorScheme) private var scheme
  private var empty: Bool { space.conversation.messages.isEmpty }
  private var dark: Bool { scheme == .dark }
  static func insertLineBreak(in draft: inout String, selection: inout TextSelection?) {
    var range = draft.endIndex..<draft.endIndex
    if case .selection(let selected) = selection?.indices { range = selected }
    draft.replaceSubrange(range, with: "\n")
    selection = TextSelection(insertionPoint: draft.index(after: range.lowerBound))
  }
  var body: some View {
    VStack(spacing: 0) {
      if empty {
        Text(space.selected == nil ? "Choose your first model" : "How can I help?")
          .font(.system(size: 32, weight: .semibold)).tracking(-0.9)
          .frame(maxWidth: .infinity, maxHeight: space.selected == nil ? nil : .infinity)
      } else {
        transcript
      }
      if space.selected == nil {
        Text("Download a model or add a local model folder to chat on this Mac.")
          .foregroundStyle(Color.detail).padding(.vertical, 20)
        HStack(spacing: 12) {
          Button("Browse models") { space.panel = .models }.buttonStyle(.borderedProminent)
          Button("Add folder…") { space.addFolder() }
        }.controlSize(.large)
      } else {
        composer
      }
    }
    .padding(.horizontal, 28)
    .onAppear { focused = true }
    .onChange(of: space.conversation.id) { focused = true }
  }

  var composer: some View {
    VStack(alignment: .leading, spacing: 14) {
      if !space.attachments.isEmpty {
        ImageStrip(images: space.attachments) { id in
          space.attachments.removeAll { $0.id == id }
        }
      }
      TextField(
        "Message Inferrax UI", text: $space.draft, selection: $selection,
        prompt: Text("Message Inferrax UI").foregroundColor(.detail), axis: .vertical
      )
      .lineLimit(2...7)
      .font(.system(size: 16)).textFieldStyle(.plain)
      .focused($focused)
      .onKeyPress(.return, phases: .down) { event in
        if event.modifiers.contains(.shift) || event.modifiers.contains(.control) {
          Self.insertLineBreak(in: &space.draft, selection: &selection)
          return .handled
        }
        if space.canSend { space.send() }
        return .handled
      }
      .padding(.horizontal, 5).padding(.top, 4)
      HStack(spacing: 10) {
        Menu {
          ForEach(space.models) { model in
            Button {
              space.choose(model)
            } label: {
              if model == space.selected {
                Label(model.name, systemImage: "checkmark")
              } else {
                Text(model.name)
              }
            }
          }
          Divider()
          Button("Manage models…") { space.panel = .models }
        } label: {
          HStack(spacing: 7) {
            Image(systemName: "cube").foregroundStyle(dark ? Color.nightBlue : .ocean)
            Text(space.selected?.title ?? "Choose model").fontWeight(.medium)
              .lineLimit(1).truncationMode(.middle).frame(maxWidth: 205, alignment: .leading)
          }.padding(.horizontal, 10).frame(height: 30)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
        }.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize().disabled(space.busy)
        ContextButton(space: space)
        Spacer(minLength: 0)
        if space.canAttach {
          IconButton(title: "Attach images", symbol: "photo.badge.plus") {
            space.attachImages()
          }.disabled(space.busy)
        }
        if space.selected?.usesGemma != true {
          Button {
            var value = space.config
            value.thinking.toggle()
            space.apply(value)
          } label: {
            Image(systemName: "brain").font(.system(size: 17))
              .foregroundStyle(
                space.config.thinking ? (dark ? Color.nightBlue : .ocean) : .secondary
              )
              .frame(width: 30, height: 30)
              .background(Color.ocean.opacity(space.config.thinking ? 0.13 : 0), in: Circle())
          }.buttonStyle(.plain).help(
            space.config.thinking ? "Turn off thinking" : "Turn on thinking"
          )
          .accessibilityLabel("Thinking").accessibilityValue(space.config.thinking ? "On" : "Off")
          .disabled(space.busy)
        }
        Button {
          if space.generating { space.task?.cancel() } else { space.send() }
        } label: {
          Image(systemName: space.generating ? "stop.fill" : "arrow.up")
            .font(.system(size: space.generating ? 13 : 17, weight: .bold))
            .foregroundStyle(.white).frame(width: 34, height: 34)
            .background(
              Color.ocean.opacity(space.canSend || space.generating ? 1 : 0.56), in: Circle())
        }.buttonStyle(.plain).disabled(!space.canSend && !space.generating)
          .accessibilityLabel(space.generating ? "Stop response" : "Send message")
          .help(
            space.generating
              ? "Stop response" : "Send with Return, new line with Control-Return or Shift-Return")
      }
    }
    .padding(15)
    .frame(maxWidth: .infinity)
    .background(dark ? Color(white: 0.185) : .white, in: RoundedRectangle(cornerRadius: 22))
    .overlay(
      RoundedRectangle(cornerRadius: 22).strokeBorder(
        (focused ? Color.ocean : Color.primary).opacity(focused ? 0.34 : 0.13))
    )
    .shadow(color: .black.opacity(dark ? 0.19 : 0.045), radius: 12, y: 5)
    .onTapGesture { focused = true }
  }

  @State private var followResponse = true
  var transcript: some View {
    ScrollViewReader { reader in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 21) {
          ForEach(space.conversation.messages) { message in
            let latest = space.conversation.messages.last?.id == message.id
            MessageRow(
              space: space, message: message, loading: space.engine.phase == .starting,
              active: latest && space.generating)
            if latest && message.role == "assistant" && message.usedThinking == true
              && !message.hasAnswer && (!message.reasoning.isEmpty || message.limited)
            {
              Button("Retry without thinking") { space.answerDirectly() }
                .help(
                  "Start this reply over without reasoning. Your Thinking preference stays unchanged."
                )
            }
          }
          if !space.busy {
            Button(action: { space.retry() }) {
              Label(
                space.conversation.messages.last?.role == "user" ? "Try again" : "Regenerate",
                systemImage: "arrow.clockwise")
            }.buttonStyle(.plain).foregroundStyle(Color.detail)
          }
          Color.clear.frame(height: 1).id("end")
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 16)
      }
      .clipped()
      .defaultScrollAnchor(.bottom, for: .initialOffset)
      .onScrollGeometryChange(for: Bool.self) { geometry in
        geometry.visibleRect.maxY >= geometry.contentSize.height - 36
      } action: { _, atEnd in
        if atEnd { followResponse = true }
      }
      .onScrollPhaseChange { _, phase in
        if phase == .interacting { followResponse = false }
      }
      .onChange(of: space.conversation.messages.count) {
        followResponse = true
        reader.scrollTo("end")
      }
      .onChange(of: space.generating) {
        if followResponse { reader.scrollTo("end") }
      }
      .onChange(of: space.conversation.messages.last?.content) {
        if followResponse { reader.scrollTo("end") }
      }
    }.padding(.bottom, 12)
  }
}

struct ContextButton: View {
  let space: Workspace

  var body: some View {
    let reply = space.conversation.messages.last
    let limit = space.config.context
    let used = reply?.contextLimit == limit ? reply?.usedContext : nil
    let estimated = reply?.tokens == nil && (reply?.estimatedTokens ?? 0) > 0
    let label = limit.isMultiple(of: 1024) ? "\(limit / 1024)K" : limit.formatted()
    let fraction = min(1, Double(used ?? 0) / Double(max(1, limit)))
    let help =
      used.map {
        "\(estimated ? "About " : "")\($0.formatted()) of \(limit.formatted()) context tokens used for this turn, including prompt and generation. Click for settings."
      } ?? "Context window and reply settings"
    Button {
      space.panel = .settings
    } label: {
      HStack(spacing: 6) {
        if let used {
          ZStack {
            Circle().stroke(Color.primary.opacity(0.16), lineWidth: 2)
            Circle().trim(from: 0, to: fraction)
              .stroke(
                fraction >= 0.9 ? Color.orange : Color.ocean,
                style: StrokeStyle(lineWidth: 2, lineCap: .round)
              )
              .rotationEffect(.degrees(-90))
          }.frame(width: 13, height: 13)
          ViewThatFits(in: .horizontal) {
            Text("\(estimated ? "≈" : "")\(used.formatted()) / \(label)").fixedSize()
            Text(fraction.percentage)
          }
        } else {
          Image(systemName: "slider.horizontal.3")
          Text(label)
        }
      }.foregroundStyle(Color.detail).monospacedDigit().lineLimit(1)
    }.buttonStyle(.plain).help(help).accessibilityLabel(help)
  }
}

struct CopyButton: View {
  var text: String
  var title = "Copy"
  @State private var copied = false
  var body: some View {
    IconButton(title: copied ? "Copied" : title, symbol: copied ? "checkmark" : "doc.on.doc") {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text, forType: .string)
      copied = true
      Task {
        try? await Task.sleep(for: .seconds(1.6))
        copied = false
      }
    }
  }
}

struct TokenRate: View {
  let speed: Double
  let estimated: Bool

  var body: some View {
    let value = speed.formatted(.number.precision(.fractionLength(1)))
    let prefix = estimated ? "≈" : ""
    Text("\(prefix)\(value) tok/s")
      .monospacedDigit()
      .accessibilityLabel(
        estimated ? "About \(value) tokens per second" : "\(value) tokens per second"
      )
      .help(
        estimated
          ? "Estimated from streamed output"
          : "Average generation speed after the first output, measured on this Mac")
  }
}

struct MessageRow: View {
  let space: Workspace
  let message: Message
  let loading: Bool
  let active: Bool
  private var stopReason: String {
    guard message.limited else { return "Generation ended before an answer was returned." }
    if let used = message.usedContext, let limit = message.contextLimit, used >= limit {
      return "Context full. Start a new chat or increase the context window in Settings."
    }
    if !message.hasAnswer && message.usedThinking == true {
      return
        "Thinking used the entire reply limit. Increase the limit in Settings or retry without thinking."
    }
    return "Reply limit reached. Increase it in Settings."
  }
  var body: some View {
    if message.role == "user" {
      HStack {
        Spacer(minLength: 48)
        VStack(alignment: .trailing, spacing: 8) {
          if let images = message.images, !images.isEmpty { ImageStrip(images: images) }
          if message.hasAnswer { ChatContent(text: message.content, streaming: false, user: true) }
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .background(Color.ocean.opacity(0.11), in: RoundedRectangle(cornerRadius: 17))
      }
    } else {
      VStack(alignment: .leading, spacing: 7) {
        HStack {
          Monogram().fill(Color.ocean).frame(width: 17, height: 15)
          Text(message.model ?? "Inferrax").fontWeight(.semibold)
            .lineLimit(1).truncationMode(.middle)
          if let tokens = message.tokens {
            HStack(spacing: 5) {
              Text("\(tokens) tokens")
              if let speed = message.tokensPerSecond {
                Text("·")
                TokenRate(speed: speed, estimated: false)
              }
            }.font(.caption).foregroundStyle(Color.detail).fixedSize()
          }
          Spacer()
          if !active && message.hasAnswer {
            let playing = space.speech.messageID == message.id
            IconButton(
              title: playing ? "Stop reading" : "Read aloud",
              symbol: playing ? "stop.circle" : "speaker.wave.2", selected: playing
            ) { [space] in
              space.speech.toggle(message) { [weak space] error in space?.error = error }
            }
          }
          if !message.content.isEmpty { CopyButton(text: message.content) }
        }
        let thinking = active && !message.hasAnswer && message.usedThinking == true
        if !message.reasoning.isEmpty {
          DisclosureGroup(thinking ? "Thinking…" : "Reasoning") {
            // Keep live layout bounded even when a model reasons for thousands of tokens.
            Text(verbatim: active ? String(message.reasoning.suffix(1600)) : message.reasoning)
              .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
          }.foregroundStyle(Color.detail)
        }
        let text = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty && active {
          HStack(spacing: 9) {
            ProgressView().controlSize(.small)
            if loading {
              Text("Loading model…")
            } else if thinking, let output = message.estimatedTokens, let limit = message.replyLimit
            {
              Text("≈\(output) of \(limit) reply tokens").monospacedDigit()
            } else {
              Text(thinking ? "Starting reasoning…" : "Generating…")
            }
          }.foregroundStyle(Color.detail)
        } else if text.isEmpty {
          Text(stopReason).foregroundStyle(Color.detail)
        } else {
          ChatContent(text: message.content, streaming: active)
        }
        if message.limited && !text.isEmpty {
          Text(stopReason).foregroundStyle(Color.detail)
        }
      }
    }
  }
}
