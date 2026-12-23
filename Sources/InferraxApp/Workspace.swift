import SwiftUI

enum Panel { case chat, models, general, settings, api }

@MainActor @Observable
final class Workspace {
  let engine = Engine()
  var panel = Panel.chat
  var historyOpen = false
  var showAbout = false
  var models: [LocalModel]
  var selected: LocalModel?
  var config: Configuration
  var conversation = Conversation()
  var history: [Conversation]
  var draft = ""
  var error: String?
  var task: Task<Void, Never>?
  var download: Task<Void, Never>?
  var remoteModel: CatalogModel?
  var downloading: String?
  var progress = 0.0
  var draftInstalled = FileManager.default.fileExists(
    atPath: CatalogModel.draft.folder.appending(path: "model.safetensors").path)
  private var retryDirectly = false
  var busy: Bool { task != nil }
  var generating: Bool {
    busy && conversation.messages.last?.role == "assistant" && panel == .chat && sending
  }
  private var sending = false
  private let defaults = UserDefaults.standard
  private let historyURL: URL

  init(historyURL: URL = URL.applicationSupportDirectory.appending(path: "Inferrax/Chats.json")) {
    self.historyURL = historyURL
    let found = LocalModel.scan(UserDefaults.standard.stringArray(forKey: "imports") ?? [])
    models = found
    selected = found.first { $0.id == UserDefaults.standard.string(forKey: "model") } ?? found.first
    config =
      UserDefaults.standard.data(forKey: "configuration").flatMap {
        try? JSONDecoder().decode(Configuration.self, from: $0)
      } ?? Configuration()

    history =
      (try? JSONDecoder().decode([Conversation].self, from: Data(contentsOf: historyURL))) ?? []
    if !draftInstalled { config.useDFlash = nil }
  }

  func choose(_ model: LocalModel) {
    guard !busy else { return }
    error = nil
    engine.failure = nil
    if selected != model {
      engine.stop()
      selected = model
      defaults.set(model.id, forKey: "model")
      if let limit = model.limit, config.context > limit {
        var updated = config
        updated.context = limit
        updated.maxTokens = min(updated.maxTokens, limit / 2)
        apply(updated)
      }
    }
    panel = .chat
  }

  func addFolder() {
    let picker = NSOpenPanel()
    picker.canChooseFiles = false
    picker.canChooseDirectories = true
    picker.prompt = "Add model"
    picker.message =
      "Select the MLX folder containing config.json, tokenizer.json and SafeTensors weights."
    guard picker.runModal() == .OK, let url = picker.url else { return }
    do {
      let model = try LocalModel(folder: url)
      if !models.contains(model) {
        let paths = defaults.stringArray(forKey: "imports") ?? []
        defaults.set(Array(Set(paths + [model.id])), forKey: "imports")
        models.append(model)
      }
      choose(model)
    } catch {
      self.error =
        (error as? Problem)?.errorDescription
        ?? "Choose a complete MLX folder with config.json, tokenizer.json and all SafeTensors weights."
    }
  }

  func install(_ item: CatalogModel) {
    guard download == nil else { return }
    error = nil
    downloading = item.id
    progress = 0
    download = Task { [self] in
      defer {
        download = nil
        downloading = nil
      }
      do {
        let folder = try await Downloader.install(item) { [weak self] fraction in
          Task { @MainActor in
            guard let self, self.downloading == item.id else { return }
            self.progress = min(1, fraction)
          }
        }
        if item.isDraft {
          draftInstalled = true
        } else {
          let model = try LocalModel(folder: folder)
          models.append(model)
          if item.repository != nil { remoteModel = nil }
          if selected == nil { choose(model) }
        }
      } catch {
        if Task.isCancelled {
          if item.repository != nil { remoteModel = nil }
        } else {
          self.error = error.localizedDescription
        }
      }
    }
  }

  func apply(_ value: Configuration) {
    guard !busy else { return }
    error = nil
    do {
      try value.validate(selected)
      let restart =
        engine.ready
        && (value.port != config.port || value.context != config.context
          || value.useDFlash != config.useDFlash)
      if restart { engine.stop() }
      config = value
      defaults.set(try JSONEncoder().encode(value), forKey: "configuration")
      if restart { start() }
    } catch { self.error = error.localizedDescription }
  }

  func start() {
    guard !busy else { return }
    guard let selected else {
      panel = .models
      return
    }
    error = nil
    task = Task {
      defer { task = nil }
      do { try await engine.start(config, model: selected) } catch {
        if !Task.isCancelled { self.error = error.localizedDescription }
      }
    }
  }

  func send() {
    guard !busy else { return }
    guard let selected else {
      panel = .models
      return
    }
    let input = draft.trimmingCharacters(in: .newlines)
    guard input.contains(where: { !$0.isWhitespace }) else { return }
    draft = ""
    conversation.messages.append(Message(role: "user", content: input))
    generate(selected)
  }

  func answerDirectly() {
    if sending {
      retryDirectly = true
      task?.cancel()
    } else {
      retry(withoutThinking: true)
    }
  }

  func retry(withoutThinking: Bool = false) {
    guard !busy, let selected else { return }
    if conversation.messages.last?.role == "assistant" { conversation.messages.removeLast() }
    guard conversation.messages.last?.role == "user" else { return }
    generate(selected, withoutThinking: withoutThinking)
  }

  private func generate(_ model: LocalModel, withoutThinking: Bool = false) {
    var options = config
    if withoutThinking { options.thinking = false }
    error = nil
    engine.failure = nil
    let previous = conversation.messages
    let placeholder = Message(
      role: "assistant", content: "", model: model.title,
      contextLimit: options.context, replyLimit: options.maxTokens, usedThinking: options.thinking)
    conversation.messages.append(placeholder)
    sending = true
    task = Task {
      defer {
        sending = false
        task = nil
        if retryDirectly {
          retryDirectly = false
          retry(withoutThinking: true)
        } else {
          if let last = conversation.messages.last,
            !last.hasAnswer && last.reasoning.isEmpty && !last.limited
          {
            conversation.messages.removeLast()
          }
          conversation.updated = Date()
          history.removeAll { $0.id == conversation.id }
          history.insert(conversation, at: 0)
          save()
        }
      }
      do {
        try await engine.start(config, model: model)
        try Task.checkCancellation()
        if options.decoding?.sampling == true && !engine.supportsSampling {
          throw Problem(
            "This server only supports greedy decoding. Choose another API port to use the bundled engine or switch to Greedy."
          )
        }
        var request = try Chat.request(previous, model: model.name, config: options)
        var initial = placeholder
        // Older local servers can still stream if preflight counting is unavailable.
        if let count = try? await Chat.countPrompt(request, session: Engine.session) {
          initial.promptTokens = count
          let remaining = options.context - count
          guard remaining > 0 else {
            throw Problem("Context full. Start a new chat or increase the context window.")
          }
          if remaining < options.maxTokens {
            options.maxTokens = remaining
            initial.replyLimit = remaining
            request = try Chat.request(previous, model: model.name, config: options)
          }
          conversation.messages[previous.count] = initial
        }
        try Task.checkCancellation()
        try await Chat.stream(
          request, model: model.title, session: Engine.session, initial: initial
        ) {
          [self] message in
          conversation.messages[previous.count] = message
        }
      } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
  }

  func open(_ chat: Conversation = Conversation()) {
    guard !busy else { return }
    conversation = chat
    draft = ""
    panel = .chat
    historyOpen = false
  }

  func remove(_ chat: Conversation) {
    guard !busy else { return }
    history.removeAll { $0.id == chat.id }
    if chat.id == conversation.id { open() }
    save()
  }

  private func save() {
    do {
      try FileManager.default.createDirectory(
        at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(history).write(to: historyURL, options: .atomic)
    } catch { self.error = "Couldn’t save chats. \(error.localizedDescription)" }
  }

  func quit() {
    retryDirectly = false
    task?.cancel()
    download?.cancel()
    engine.stop()
  }
}
