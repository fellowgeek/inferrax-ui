import SwiftUI

enum Panel { case chat, telemetry, models, general, settings, api }

@MainActor @Observable
final class Workspace {
  let engine = Engine()
  let speech = ReplySpeech()
  var panel = Panel.chat
  var windowVisible = true
  var historyOpen = false
  var showAbout = false
  var models: [LocalModel]
  var selected: LocalModel?
  var config: Configuration
  var conversation = Conversation()
  var history: [Conversation]
  var draft = ""
  var attachments: [ChatImage] = []
  var canAttach: Bool {
    guard let selected else { return false }
    return selected.usesGemma || (engine.matches(config, model: selected) && engine.supportsImages)
  }

  var canSend: Bool {
    !busy && (!attachments.isEmpty || draft.contains { !$0.isWhitespace })
  }

  var error: String?
  var task: Task<Void, Never>? {
    didSet { if task == nil { reconnectIfNeeded() } }
  }
  private var reconnect: Task<Void, Never>?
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
  private let defaults: UserDefaults
  private let historyURL: URL

  init(
    historyURL: URL = URL.applicationSupportDirectory.appending(path: "Inferrax/Chats.json"),
    defaults: UserDefaults = .standard
  ) {
    self.defaults = defaults
    self.historyURL = historyURL
    let found = LocalModel.scan(defaults.stringArray(forKey: "imports") ?? [])
    models = found
    selected = found.first { $0.id == defaults.string(forKey: "model") } ?? found.first
    config =
      defaults.data(forKey: "configuration").flatMap {
        try? JSONDecoder().decode(Configuration.self, from: $0)
      } ?? Configuration()

    history =
      (try? JSONDecoder().decode([Conversation].self, from: Data(contentsOf: historyURL))) ?? []
    if let limit = selected?.limit { config.context = min(config.context, limit) }
    if let selected, selected.supportsDFlash && !selected.hasBundledDraft && !draftInstalled {
      config.useDFlash = nil
    }
  }

  func choose(_ model: LocalModel) {
    guard !busy else { return }
    error = nil
    engine.failure = nil
    defaults.set(model.id, forKey: "model")
    if selected != model {
      engine.stop()
      selected = model
      if model.supportsDFlash && !model.hasBundledDraft && !draftInstalled {
        config.useDFlash = nil
      }
      if let limit = model.limit, config.context > limit {
        var updated = config
        updated.context = limit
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
      "Select a RAX or MLX folder with its configuration, tokenizer and all model files."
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
        ?? "Choose a complete RAX or MLX folder with its tokenizer and all weight files."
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
          if remoteModel?.id == item.id { remoteModel = nil }
          if selected == nil { choose(model) }
        }
      } catch {
        if Task.isCancelled {
          if remoteModel?.id == item.id { remoteModel = nil }
        } else {
          self.error = error.localizedDescription
        }
      }
    }
  }

  func apply(_ value: Configuration) {
    guard value != config else { return }
    do {
      try value.validate(selected)
      defaults.set(try JSONEncoder().encode(value), forKey: "configuration")
      if value.startServerOnLaunch == true, config.startServerOnLaunch != true, let selected {
        // The first available model may have been selected implicitly.
        defaults.set(selected.id, forKey: "model")
      }
      config = value
      error = nil
      reconnectIfNeeded()
    } catch { self.error = error.localizedDescription }
  }

  // Coalesce edits to the port and context. Let an active reply finish on its original server.
  private func reconnectIfNeeded() {
    reconnect?.cancel()
    guard !busy, engine.ready, let selected, !engine.matches(config, model: selected) else {
      return
    }
    reconnect = Task {
      try? await Task.sleep(for: .milliseconds(500))
      guard !Task.isCancelled, !busy, engine.ready, !engine.matches(config, model: selected) else {
        return
      }
      start()
    }
  }

  func startServerIfConfigured() {
    guard config.startServerOnLaunch == true else { return }
    // Never load a different model automatically if the saved folder disappeared.
    guard let selected, selected.id == defaults.string(forKey: "model") else {
      error = "The saved model is unavailable. Choose a model to start the local API."
      return
    }
    start()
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

  func attachImages() {
    guard canAttach, !busy else { return }
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.image]
    picker.allowsMultipleSelection = true
    picker.prompt = "Attach"
    guard picker.runModal() == .OK else { return }
    let urls = picker.urls
    task = Task {
      defer { task = nil }
      do {
        let images = try await Task.detached(priority: .userInitiated) {
          try urls.map(ChatImage.init(url:))
        }.value
        attachments += images
      } catch { self.error = error.localizedDescription }
    }
  }

  private func checkImageSupport(includingDraft: Bool) -> Bool {
    let hasImages =
      (includingDraft && !attachments.isEmpty)
      || conversation.messages.contains { $0.images?.isEmpty == false }
    guard !hasImages || canAttach else {
      error =
        "Connect a model with image support in Local API, remove the attachments or start a new chat."
      return false
    }
    return true
  }

  func send() {
    guard !busy else { return }
    guard let selected else {
      panel = .models
      return
    }
    let input = draft.trimmingCharacters(in: .newlines)
    guard canSend, checkImageSupport(includingDraft: true) else { return }
    draft = ""
    conversation.messages.append(
      Message(role: "user", content: input, images: attachments.isEmpty ? nil : attachments))
    attachments.removeAll()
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
    guard !busy, let selected, checkImageSupport(includingDraft: false) else { return }
    speech.stop()
    if conversation.messages.last?.role == "assistant" { conversation.messages.removeLast() }
    guard conversation.messages.last?.role == "user" else { return }
    generate(selected, withoutThinking: withoutThinking)
  }

  private func generate(_ model: LocalModel, withoutThinking: Bool = false) {
    var options = config
    options.maxTokens = config.replyBudget
    if withoutThinking || model.usesGemma { options.thinking = false }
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
          save(history)
        }
      }
      do {
        try await engine.start(options, model: model)
        try Task.checkCancellation()
        if options.decoding?.sampling == true && !engine.supportsSampling {
          throw Problem(
            "This server only supports greedy decoding. Choose another API port to use the bundled engine or switch to Greedy."
          )
        }
        var request = try Chat.request(
          previous, model: model.name, config: options, supportsImages: engine.supportsImages)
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
            request = try Chat.request(
              previous, model: model.name, config: options, supportsImages: engine.supportsImages)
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
    speech.stop()
    conversation = chat
    draft = ""
    attachments.removeAll()
    panel = .chat
    historyOpen = false
  }

  func remove(_ chat: Conversation) {
    guard !busy else { return }
    let remaining = history.filter { $0.id != chat.id }
    guard save(remaining) else { return }
    history = remaining
    if chat.id == conversation.id { open() }
  }

  func removeAllChats() {
    guard !busy, !history.isEmpty, save([]) else { return }
    history.removeAll()
    if !conversation.messages.isEmpty { open() }
  }

  @discardableResult
  private func save(_ chats: [Conversation]) -> Bool {
    do {
      try FileManager.default.createDirectory(
        at: historyURL.deletingLastPathComponent(), withIntermediateDirectories: true)
      try JSONEncoder().encode(chats).write(to: historyURL, options: .atomic)
      return true
    } catch {
      self.error = "Couldn’t save chats. \(error.localizedDescription)"
      return false
    }
  }

  func quit() {
    speech.stop()
    reconnect?.cancel()
    retryDirectly = false
    task?.cancel()
    download?.cancel()
    engine.stop()
  }
}
