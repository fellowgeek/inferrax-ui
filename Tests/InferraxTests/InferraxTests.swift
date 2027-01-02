import AppKit
import Foundation
import SwiftUI
import Testing

@testable import InferraxApp

@Test func validateSettings() throws {
  var config = Configuration()
  try config.validate(nil)
  for port in [0, -1, 65536] {
    config.port = port
    #expect(throws: Problem.self) { try config.validate(nil) }
  }
  config.port = 18085
  config.context = 2048
  try config.validate(nil)
  #expect(config.replyBudget == 2047)
  #expect(config.maxTokens == 16_384)
  for limit in [0, -1, 65537] {
    config.maxTokens = limit
    #expect(throws: Problem.self) { try config.validate(nil) }
  }
  config.maxTokens = 512
  try config.validate(nil)
  config.context = 0
  #expect(throws: Problem.self) { try config.validate(nil) }
}

@Test func requestPreservesConversationAndSystemPrompt() throws {
  var config = Configuration()
  config.port = 18087
  config.thinking = true
  config.instructions = "Use short answers."
  let messages = [
    Message(role: "user", content: "Hello"),
    Message(role: "assistant", content: "Hi", reasoning: "internal"),
    Message(role: "user", content: "Again"),
  ]
  let request = try Chat.request(messages, model: "example", config: config)
  #expect(request.url?.absoluteString == "http://127.0.0.1:18087/v1/chat/completions")
  let data = try #require(request.httpBody)
  let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
  let turns = try #require(body["messages"] as? [[String: String]])
  #expect(turns.map { $0["role"] ?? "" } == ["system", "user", "assistant", "user"])
  #expect(turns[0]["content"] == config.instructions)
  #expect(turns[2].count == 2)
  #expect(body["enable_thinking"] as? Bool == true)
  #expect(body["max_tokens"] as? Int == 16_384)
}

@Test func streamHandlesThinkingAndUsage() throws {
  var stream = ReplyStream()
  var reply = Message(role: "assistant", content: "")
  for line in [
    ": ping",
    #"data: {"choices":[{"delta":{"reasoning_content":"reason"}}]}"#,
    #"data:{"choices":[{"delta":{"content":"a"}}]}"#,
    #"data: {"choices":[{"delta":{"content":"🦋"},"finish_reason":"length"}]}"#,
    #"data: {"choices":[],"usage":{"completion_tokens":7}}"#,
  ] {
    let done = try stream.parse(line, into: &reply)
    #expect(!done)
  }
  let done = try stream.parse("data: [DONE]", into: &reply)
  #expect(done)
  #expect(reply.reasoning == "reason")
  #expect(reply.content == "a🦋")
  #expect(reply.tokens == 7)
  #expect(reply.limited)
  #expect(throws: Problem.self) {
    _ = try stream.parse(#"data: {"error":{"message":"offline"}}"#, into: &reply)
  }
}

@Test func localImportValidatesShardsAndContext() throws {
  let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: dir) }
  func write(_ name: String, _ data: String) throws {
    try Data(data.utf8).write(to: dir.appending(path: name))
  }
  try write(
    "config.json",
    #"{"text_config":{"model_type":"qwen4_moe_text","max_position_embeddings":8192}}"#)
  try write("tokenizer.json", "{}")
  #expect(throws: (any Error).self) { _ = try LocalModel(folder: dir) }
  try write("model.safetensors", "fixture")
  let model = try LocalModel(folder: dir)
  let config = Configuration()
  #expect(throws: Problem.self) { try config.validate(model) }
  #expect(config.arguments(model).contains("127.0.0.1"))
  try write("model.safetensors.index.json", #"{"weight_map":{"x":"../bad.safetensors"}}"#)
  #expect(throws: Problem.self) { _ = try LocalModel(folder: dir) }
}

@Test func snapshotRequiresPinnedRevisionAndWeights() throws {
  let model = CatalogModel.all[0]
  #expect(throws: Problem.self) {
    _ = try Snapshot(sha: model.revision, siblings: []).files(for: model)
  }
  let entries = [
    "config.json", "tokenizer.json", "tokenizer_config.json", "model.safetensors.index.json",
    "model.safetensors", "../evil",
  ].map {
    Snapshot.File(rfilename: $0, size: 123, lfs: .init(sha256: String(repeating: "a", count: 64)))
  }
  let files = try Snapshot(sha: model.revision, siblings: entries).files(for: model)
  #expect(files.count == 5)
  #expect(!files.contains { $0.rfilename.contains("/") })
  #expect(throws: Problem.self) {
    _ = try Snapshot(sha: "wrong", siblings: entries).files(for: model)
  }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INFERRAX_TEST_MODEL"] != nil))
@MainActor func integration() async throws {
  let environment = ProcessInfo.processInfo.environment
  let model = try LocalModel(
    folder: URL(fileURLWithPath: try #require(environment["INFERRAX_TEST_MODEL"])))
  let binary = URL(fileURLWithPath: try #require(environment["INFERRAX_TEST_BINARY"]))
  var config = Configuration()
  config.context = 4096
  config.maxTokens = 32
  config.port = Int(environment["INFERRAX_TEST_PORT"] ?? "") ?? 49172
  let historyURL = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: historyURL) }
  let space = Workspace(historyURL: historyURL)
  let owner = space.engine
  defer { space.quit() }
  try await owner.start(config, model: model, binary: binary)
  #expect(owner.phase == .running)
  let modelsURL = try #require(URL(string: "\(config.address)/v1/models"))
  let (metadata, _) = try await Engine.session.data(from: modelsURL)
  let serverModels = try JSONDecoder().decode(ServerModels.self, from: metadata)
  #expect(serverModels.data.contains { $0.id == model.name })
  #expect(owner.supportsImages == serverModels.supportsImages(model.name))
  // Relaunching with startup enabled should attach to the matching API without owning it.
  let suite = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  defaults.set([model.id], forKey: "imports")
  let settings = Workspace(historyURL: historyURL, defaults: defaults)
  settings.selected = model
  var startup = config
  startup.startServerOnLaunch = true
  settings.apply(startup)
  let relaunched = Workspace(historyURL: historyURL, defaults: defaults)
  relaunched.startServerIfConfigured()
  await relaunched.task?.value
  let other = relaunched.engine
  #expect(other.phase == .external)
  #expect(other.telemetrySource == owner.telemetrySource)
  other.stop()
  #expect(other.telemetrySource == nil)
  let request = try Chat.request(
    [Message(role: "user", content: "Count from 1 to 20 in words.")], model: model.name,
    config: config)
  let promptCount = try await Chat.countPrompt(request, session: Engine.session)
  #expect(promptCount > 0)
  var answer: Message?
  try await Chat.stream(request, model: model.title, session: Engine.session) { answer = $0 }
  #expect(answer?.content.isEmpty == false)
  #expect(answer?.tokens != nil)
  #expect(answer?.promptTokens == promptCount)
  #expect((owner.memory?.phys_footprint_bytes ?? 0) > 0)
  #expect((answer?.tokensPerSecond ?? 0) > 0)
  if let source = owner.telemetrySource {
    var dashboard = try await source.snapshot()
    for _ in 0..<20 where dashboard.sample.recent.isEmpty {
      try await Task.sleep(for: .milliseconds(50))
      dashboard = try await source.snapshot()
    }
    let row = try #require(dashboard.sample.recent.last)
    #expect(row.path == "/v1/chat/completions")
    #expect(row.status == 200)
    #expect(row.promptTokens == promptCount)
    #expect(row.outputTokens == answer?.tokens)
    #expect(row.ttftMs != nil)
    #expect(dashboard.sample.totalTokensGenerated > 0)
    #expect(!dashboard.tpsHistory.isEmpty)
    #expect(dashboard.tpsHistory.count == dashboard.memGibHistory.count)
  }
  config.context = 8192
  await #expect(throws: Problem.self) {
    try await other.start(config, model: model, binary: binary)
  }
  #expect(owner.ready)
  try await owner.start(config, model: model, binary: binary)
  #expect(owner.phase == .running)

  if model.supportsDFlash && owner.supportsSampling {
    func sampled(_ seed: Int64) async throws -> String {
      var sampling = config
      sampling.decoding = DecodingOptions(sampling: true, temperature: 1.1, seed: seed)
      let prompt = Message(
        role: "user",
        content:
          "Write an imaginative opening for a science fiction novel, beginning with an unlikely character."
      )
      let request = try Chat.request([prompt], model: model.name, config: sampling)
      var message: Message?
      try await Chat.stream(request, model: model.title, session: Engine.session) { message = $0 }
      return try #require(message?.content)
    }
    let first = try await sampled(42)
    let second = try await sampled(42)
    let alternate = try await sampled(73)
    #expect(first == second)
    #expect(first != alternate)
  }
  if model.supportsDFlash && ["qwen4_moe_text", "muse_glimmer_text"].contains(model.architecture) {
    config.thinking = true
    config.maxTokens = 32
    space.config = config
    space.selected = model
    space.draft =
      "Solve a multi-step math puzzle about two trains passing in opposite directions and explain your reasoning."
    space.send()
    await space.task?.value
    #expect(!space.busy)
    #expect(space.error == nil)
    let stored = try JSONDecoder().decode([Conversation].self, from: Data(contentsOf: historyURL))
    let partial = try #require(stored.first?.messages.last)
    #expect(partial.limited && !partial.hasAnswer)
    #expect(!partial.reasoning.isEmpty)
    #expect(partial.tokens == 32)
    #expect(partial.usedContext == (partial.promptTokens ?? 0) + 32)
    space.answerDirectly()
    await space.task?.value
    #expect(space.error == nil)
    #expect(space.config.thinking)
    #expect(space.conversation.messages.count == 2)
    let direct = try #require(space.conversation.messages.last)
    #expect(direct.usedThinking == false)
    #expect(direct.hasAnswer)
    #expect(space.history.count == 1)
  }
  if model.hasBundledDraft {
    config.useDFlash = true
    config.thinking = false
    try await owner.start(config, model: model, binary: binary)
    #expect(owner.speculative?.enabled == true)
    let direct = try Chat.request(
      [Message(role: "user", content: "What is two plus two? Answer with one digit.")],
      model: model.name, config: config)
    var result: Message?
    try await Chat.stream(direct, model: model.title, session: Engine.session) { result = $0 }
    #expect(result?.content.contains("4") == true)
    #expect(result?.reasoning.isEmpty == true)
  }
}

@Test func throughputExcludesStartupAndUsesFinalTokenCount() throws {
  let start = ContinuousClock.now
  var stream = ReplyStream()
  var reply = Message(role: "assistant", content: "")
  func emit(_ json: String, _ offset: Int) throws {
    _ = try stream.parse("data: " + json, into: &reply, at: start + .milliseconds(offset))
  }
  try emit(#"{"choices":[{"delta":{"role":"assistant","content":""}}]}"#, 0)
  try emit(#"{"choices":[{"delta":{"reasoning_content":"first"}}]}"#, 5000)
  #expect(reply.tokensPerSecond == nil)
  try emit(#"{"choices":[{"delta":{"content":"second"}}]}"#, 5250)
  #expect(reply.tokensPerSecond == 4)
  #expect(reply.tokens == nil)
  try emit(#"{"choices":[{"delta":{},"finish_reason":"stop"}]}"#, 5420)
  try emit(#"{"usage":{"completion_tokens":11}}"#, 5500)
  #expect(reply.tokensPerSecond == 20)
  #expect(reply.tokens == 11)
  let restored = try JSONDecoder().decode(Message.self, from: JSONEncoder().encode(reply))
  #expect(restored.tokensPerSecond == 20)
}

@Test func throughputHandlesOlderChatsAndInsufficientTiming() throws {
  var reply = Message(role: "assistant", content: "")
  let legacy = try JSONEncoder().encode(reply)
  #expect(try JSONDecoder().decode(Message.self, from: legacy).tokensPerSecond == nil)
  let start = ContinuousClock.now
  var stream = ReplyStream()
  _ = try stream.parse(#"data: {"choices":[{"delta":{"content":"Hi"}}]}"#, into: &reply, at: start)
  _ = try stream.parse(#"data: {"usage":{"completion_tokens":2}}"#, into: &reply, at: start)
  #expect(reply.tokensPerSecond == nil)
  _ = try stream.parse(
    #"data: {"usage":{"completion_tokens":1}}"#, into: &reply, at: start + .seconds(1))
  #expect(reply.tokensPerSecond == nil)
}

@Test func thinkingUsesContextBeforeAnswer() throws {
  var reply = Message(role: "assistant", content: "", promptTokens: 100, contextLimit: 2048)
  var stream = ReplyStream()
  _ = try stream.parse(
    #"data: {"choices":[{"delta":{"reasoning_content":"begin"}}]}"#, into: &reply)
  #expect(reply.usedContext == 101)
  #expect(!reply.hasAnswer)
  _ = try stream.parse(
    #"data: {"choices":[{"delta":{},"finish_reason":"length"}],"usage":{"prompt_tokens":102,"completion_tokens":12}}"#,
    into: &reply)
  #expect(reply.limited)
  #expect(reply.usedContext == 114)
  #expect(reply.estimatedTokens == nil)
  #expect(
    try JSONDecoder().decode(Message.self, from: JSONEncoder().encode(reply)).usedContext == 114)
}

@Test func previousSettingsAndHealthRemainReadable() throws {
  let data = Data(
    #"{"port":18085,"context":8192,"maxTokens":2048,"instructions":"","thinking":true}"#.utf8)
  let config = try JSONDecoder().decode(Configuration.self, from: data)
  #expect(config.useDFlash == nil)
  #expect(config.startServerOnLaunch == nil)
  #expect(config.thinking)
  let legacy = Data(
    #"{"engine":"inferrax","model":"test","max_model_len":8192,"status":"ok"}"#.utf8)
  #expect(try JSONDecoder().decode(Health.self, from: legacy).memory == nil)
  let dataWithMetrics = Data(
    #"{"engine":"inferrax","model":"test","max_model_len":8192,"status":"ok","memory":{"phys_footprint_bytes":31000000000},"speculative":{"enabled":true,"format":"mxfp4"}}"#
      .utf8)
  let health = try JSONDecoder().decode(Health.self, from: dataWithMetrics)
  #expect(health.memory?.phys_footprint_bytes == 31_000_000_000)
  #expect(health.speculative?.enabled == true)
  #expect(health.supports_telemetry == nil)
}

@Test func draftRequiresOptInAndCompatibleModel() throws {
  let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
  defer { try? FileManager.default.removeItem(at: dir) }
  for name in ["tokenizer.json", "model.safetensors"] {
    try Data("fixture".utf8).write(to: dir.appending(path: name))
  }
  let json = dir.appending(path: "config.json")
  try Data(
    #"{"model_type":"qwen4_moe_text","hidden_size":2048,"num_hidden_layers":40,"vocab_size":248320,"num_experts":256}"#
      .utf8
  ).write(to: json)
  let model = try LocalModel(folder: dir)
  var config = Configuration()
  #expect(!config.arguments(model).contains("--draft"))
  config.useDFlash = true
  #expect(
    config.arguments(model).suffix(4) == [
      "--draft", CatalogModel.draft.folder.path, "--draft-format", "mxfp4",
    ])
  try Data(#"{"model_type":"qwen3_5_text"}"#.utf8).write(to: json)
  let other = try LocalModel(folder: dir)
  #expect(!config.arguments(other).contains("--draft"))
}

@Test func huggingFaceInputAndShardValidation() throws {
  let (owner, repo) = try ModelLookup.repository(
    " https://huggingface.co/mlx-community/Qwen3.5-9B-4bit/ ")
  #expect(owner == "mlx-community")
  #expect(repo == "Qwen3.5-9B-4bit")
  #expect(try ModelLookup.repository("owner/model").1 == "model")
  for bad in [
    "https://example.org/a/b", "https://huggingface.co/a/b/tree/main", "a/../b", "a/..", "a/%2F",
    "model", "a/b?x",
  ] {
    #expect(throws: Problem.self) { _ = try ModelLookup.repository(bad) }
  }
  let data = Data(
    #"{"weight_map":{"a":"model-01.safetensors","b":"model-02.safetensors","c":"model-01.safetensors"}}"#
      .utf8)
  #expect(try ModelLookup.weights(data).count == 2)
  #expect(throws: Problem.self) {
    _ = try ModelLookup.weights(Data(#"{"weight_map":{"a":"../invalid.safetensors"}}"#.utf8))
  }
}

@Test func remoteModelPinsOnlyIndexedShards() throws {
  let files: Set<String> = [
    "config.json", "tokenizer.json", "model.safetensors.index.json", "model-01.safetensors",
    "model-02.safetensors",
  ]
  let model = CatalogModel.remote(
    owner: "owner", name: "checkpoint", revision: "snapshot", files: files)
  #expect(model.url.absoluteString == "https://huggingface.co/owner/checkpoint")
  #expect(model.id == "owner--checkpoint")
  let entries = files.union(["other.py", "unused.safetensors"]).map {
    Snapshot.File(
      rfilename: $0, size: 5_400_000_000, lfs: .init(sha256: String(repeating: "a", count: 64)))
  }
  let valid = try Snapshot(sha: "snapshot", siblings: entries).files(for: model)
  #expect(Set(valid.map(\.rfilename)) == files)
  #expect(throws: Problem.self) {
    _ = try Snapshot(sha: "snapshot", siblings: Array(valid.dropLast())).files(for: model)
  }
}

@Test func samplingRequestAndPreferences() throws {
  func body(_ config: Configuration) throws -> [String: Any] {
    let request = try Chat.request(
      [Message(role: "user", content: "Test")], model: "test", config: config)
    let data = try #require(request.httpBody)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
  }
  var config = Configuration()
  let greedy = try body(config)
  #expect(greedy["temperature"] as? Int == 0)
  #expect(greedy["seed"] == nil)
  config.appearance = .dark
  config.decoding = DecodingOptions(sampling: true, temperature: 0.7, topP: 0.8, topK: 23, seed: 0)
  let saved = try JSONDecoder().decode(Configuration.self, from: JSONEncoder().encode(config))
  #expect(saved == config)
  let sampled = try body(saved)
  #expect(sampled["temperature"] as? Double == 0.7)
  #expect(sampled["seed"] as? Int == 0)
  #expect(sampled["top_p"] as? Double == 0.8)
  #expect(sampled["top_k"] as? Int == 23)
  config.decoding?.seed = nil
  #expect(try body(config)["seed"] == nil)
  config.decoding?.topP = 0
  #expect(throws: Problem.self) { try config.validate(nil) }
  config.decoding?.sampling = false
  #expect(try body(config)["top_p"] == nil)
}

@Test @MainActor func loginLaunchStaysInMenuBar() {
  let event = NSAppleEventDescriptor(
    eventClass: kCoreEventClass, eventID: kAEOpenApplication, targetDescriptor: nil,
    returnID: Int16(kAutoGenerateReturnID), transactionID: Int32(kAnyTransactionID))
  #expect(!Application.isLoginLaunch(nil))
  #expect(!Application.isLoginLaunch(event))
  event.setParam(
    NSAppleEventDescriptor(enumCode: keyAELaunchedAsLogInItem), forKeyword: keyAEPropData)
  #expect(Application.isLoginLaunch(event))
}

@Test func fencedCodeKeepsFirstLineAndWhitespace() {
  let text =
    "Here’s `hello`.\n\n```swift title=demo\nlet x = 42\n    print(x)\n```\n\nNext\n~~~\nfirst()\nsecond()\n~~~"
  #expect(
    ChatPart.parse(text) == [
      .prose("Here’s `hello`."), .block(language: "swift", source: "let x = 42\n    print(x)"),
      .prose("Next"), .block(language: "", source: "first()\nsecond()"),
    ])
  #expect(
    ChatPart.parse("````markdown\n```\n````") == [.block(language: "markdown", source: "```")])
  #expect(
    ChatPart.parse("Here is the result\n\n    first\n        second\n\nEnd") == [
      .prose("Here is the result"), .block(language: "", source: "first\n    second"),
      .prose("End"),
    ])
}

@Test func incompleteCodeStaysInBlock() {
  #expect(
    ChatPart.parse("```py\nif True:\n    print('🦋')") == [
      .block(language: "py", source: "if True:\n    print('🦋')")
    ])
  #expect(ChatPart.parse("```\r\none\r\ntwo\r\n```") == [.block(language: "", source: "one\ntwo")])
  #expect(ChatPart.parse("Use `print()` here.") == [.prose("Use `print()` here.")])
}

@Test func snippetHighlightsWithoutChangingSource() {
  for dark in [false, true] {
    for (lang, code) in [
      ("python", "def f(x):\n    return '💙' # comment"), ("sql", "SELECT 1 -- comment"),
      ("swift", "let name = \"hello\" // hi"),
    ] {
      let result = SnippetStyle.highlight(code, language: lang, dark: dark)
      #expect(String(result.characters) == code)
      #expect(result.runs.count > 2)
    }
  }
}

@Test func assistantMarkdownBlocks() throws {
  let blocks = MarkdownBlock.parse(
    """
    ## 1. Getting started

    1. Read the **guide**
       - First step
    2. Try it

    > A note

    ---
    """)
  let title = try #require(blocks.first)
  #expect(title.heading == 2)
  #expect(String(title.text.characters) == "1. Getting started")
  #expect(blocks.compactMap(\.marker) == ["1.", "•", "2."])
  #expect(blocks.map(\.depth) == [0, 1, 2, 1, 0, 0])
  #expect(blocks.first(where: \.quotation)?.text == AttributedString("A note"))
  #expect(blocks.last?.divider == true)
}

@Test func markdownInlineStylesAndLinks() throws {
  let blocks = MarkdownBlock.parse(
    "**Bold** *italic* `var x` [Web](https://example.org) [Local](file:///tmp/example)")
  let body = try #require(blocks.first?.text)
  #expect(String(body.characters) == "Bold italic var x Web Local")
  let styles = body.runs.compactMap(\.inlinePresentationIntent)
  #expect(styles.contains(.stronglyEmphasized))
  #expect(styles.contains(.emphasized))
  #expect(styles.contains(.code))
  #expect(body.runs.compactMap(\.link).map(\.absoluteString) == ["https://example.org"])
}

@Test func markdownTablePreservesEmptyCellsAndAlignment() throws {
  let blocks = MarkdownBlock.parse(
    """
    | Name | Type | Count |
    | :--- | :--: | ---: |
    | One  |      | 42 |
    |      | Two  | |
    """)
  let table = try #require(blocks.first)
  #expect(table.columns == [.left, .center, .right])
  #expect(
    table.cells.map { $0.map { String($0.characters) } } == [
      ["Name", "Type", "Count"], ["One", "", "42"], ["", "Two", ""],
    ])
}

@Test func fencedMarkdownIsLiteralDuringStreaming() {
  let text = "## A heading\n\n```markdown\n# Literal\n**unchanged**"
  #expect(
    ChatPart.parse(text) == [
      .prose("## A heading"), .block(language: "markdown", source: "# Literal\n**unchanged**"),
    ])
}

@Test @MainActor func menuBarUsesMonochromeTemplate() throws {
  _ = NSApplication.shared
  let icon = Monogram.menuBarIcon()
  #expect(icon.isTemplate)
  #expect(icon.size == NSSize(width: 17, height: 15))
  let data = try #require(icon.tiffRepresentation)
  let bitmap = try #require(NSBitmapImageRep(data: data))
  var hasMark = false
  var hasTransparency = false
  for y in 0..<bitmap.pixelsHigh {
    for x in 0..<bitmap.pixelsWide {
      let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
      if color.alphaComponent > 0.5 {
        hasMark = true
        #expect(
          color.redComponent == color.greenComponent && color.greenComponent == color.blueComponent)
      }
      if color.alphaComponent == 0 { hasTransparency = true }
    }
  }
  #expect(hasMark && hasTransparency)
}

@Test @MainActor func titleBarDoubleClickZoomsWindow() throws {
  _ = NSApplication.shared
  final class ZoomWindow: NSWindow {
    var zoomCount = 0
    override func zoom(_ sender: Any?) { zoomCount += 1 }
  }
  let window = ZoomWindow(
    contentRect: NSRect(x: 0, y: 0, width: 840, height: 650),
    styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
  let title = TitleBarDragArea.DragView()
  window.contentView = title
  let click = try #require(
    NSEvent.mouseEvent(
      with: .leftMouseDown, location: NSPoint(x: 400, y: 630),
      modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil,
      eventNumber: 1, clickCount: 2, pressure: 1))
  title.mouseDown(with: click)
  #expect(window.zoomCount == 1)
  #expect(!window.styleMask.contains(.fullScreen))
}

@Test func percentagePrecision() {
  for (fraction, expected) in [(0.0, "0.0"), (0.23134, "23.1"), (0.99999, "100.0")] {
    let digits = expected.replacingOccurrences(
      of: ".", with: Locale.current.decimalSeparator ?? ".")
    #expect(fraction.percentage.contains(digits))
  }
}

@Test @MainActor func modifiedReturnReplacesSelectionAndAdvancesCaret() {
  var draft = "🌕 hello"
  var selection: TextSelection? = TextSelection(range: draft.range(of: " ")!)
  ChatView.insertLineBreak(in: &draft, selection: &selection)
  #expect(draft == "🌕\nhello")
  ChatView.insertLineBreak(in: &draft, selection: &selection)
  #expect(draft == "🌕\n\nhello")
  selection = nil
  ChatView.insertLineBreak(in: &draft, selection: &selection)
  #expect(draft == "🌕\n\nhello\n")
}

@Test @MainActor func settingsPersistDuringRequestsAndRejectInvalidChanges() throws {
  let suite = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  defer { defaults.removePersistentDomain(forName: suite) }
  let file = FileManager.default.temporaryDirectory.appending(path: suite)
  let workspace = Workspace(historyURL: file, defaults: defaults)
  workspace.task = Task {}
  var config = workspace.config
  config.context = 4096
  config.appearance = .dark
  config.instructions = "Be concise."
  config.decoding = DecodingOptions(sampling: true, seed: 0)
  workspace.apply(config)
  #expect(Workspace(historyURL: file, defaults: defaults).config == config)
  var invalid = config
  invalid.port = -1
  workspace.apply(invalid)
  #expect(workspace.config == config)
  #expect(Workspace(historyURL: file, defaults: defaults).config == config)
  workspace.task = nil
}

@Test @MainActor func deleteAllChatsPersistsAndClearsActiveConversation() throws {
  let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  let workspace = Workspace(historyURL: file)
  let chat = Conversation(messages: [Message(role: "user", content: "hello")])
  workspace.open(chat)
  workspace.history = [chat, Conversation()]
  workspace.task = Task {}
  workspace.removeAllChats()
  #expect(workspace.history.count == 2)
  workspace.task = nil
  workspace.removeAllChats()
  #expect(workspace.history.isEmpty)
  #expect(workspace.conversation.messages.isEmpty)
  #expect(workspace.conversation.id != chat.id)
  #expect(try JSONDecoder().decode([Conversation].self, from: Data(contentsOf: file)).isEmpty)
}

@Test func modelImageCapabilities() throws {
  let data = Data(
    """
    {"data":[{"id":"text","vision":false,"input_modalities":["text"]},
    {"id":"vision","input_modalities":["text","image"]},
    {"id":"other","capabilities":{"vision":true}},{"id":"legacy"}]}
    """.utf8)
  let models = try JSONDecoder().decode(ServerModels.self, from: data)
  #expect(models.supportsImages("vision"))
  #expect(models.supportsImages("other"))
  #expect(!models.supportsImages("legacy"))
  #expect(!models.supportsImages("text"))
  #expect(!models.supportsImages("missing"))
}

@Test func imagesRoundTripAndRequireVision() throws {
  let icon = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(
      path: "Assets/InferraxUI.png")
  let image = try ChatImage(url: icon)
  let chat = Conversation(messages: [
    Message(role: "user", content: "", images: [image]),
    Message(role: "assistant", content: "Image received."),
    Message(role: "user", content: "Compare", images: [image]),
  ])
  let restored = try JSONDecoder().decode(Conversation.self, from: JSONEncoder().encode(chat))
  #expect(restored.title == "Image")
  #expect(throws: Problem.self) {
    _ = try Chat.request(restored.messages, model: "text", config: Configuration())
  }
  let request = try Chat.request(
    restored.messages, model: "vision", config: Configuration(), supportsImages: true)
  let payload = try #require(request.httpBody)
  let body = try #require(try JSONSerialization.jsonObject(with: payload) as? [String: Any])
  let messages = try #require(body["messages"] as? [[String: Any]])
  let parts = try #require(messages.first?["content"] as? [[String: Any]])
  #expect(parts.count == 1)
  let url = try #require(parts.first?["image_url"] as? [String: String])
  #expect(url["url"] == "data:image/jpeg;base64," + image.jpeg.base64EncodedString())
  let last = try #require(messages.last?["content"] as? [[String: Any]])
  #expect(last.last?["text"] as? String == "Compare")
}

@Test @MainActor func speechReadsProseAndSkipsCodeBlocks() {
  let source = "**Hello**, [world](https://example.org).\n```swift\nprint(42)\n```\nGoodbye."
  #expect(ReplySpeech.spokenText(source) == "Hello, world.\nGoodbye.")
}

@Test func builtInQwen4RequiresEveryIndexedShard() throws {
  let model = CatalogModel.qwen4
  #expect(CatalogModel.all.contains { $0.id == model.id })
  #expect(
    model.url.absoluteString == "https://huggingface.co/lmstudio-community/Qwen4-35B-A3B-MLX-4bit")
  let shards = (1...7).map { "model-0000\($0)-of-00007.safetensors" }
  let files =
    [
      "config.json", "tokenizer.json", "tokenizer_config.json", "chat_template.jinja",
      "generation_config.json", "model.safetensors.index.json",
    ] + shards
  let entries = files.map {
    Snapshot.File(
      rfilename: $0, size: 5_400_000_000, lfs: .init(sha256: String(repeating: "a", count: 64)))
  }
  #expect(
    try Snapshot(sha: model.revision, siblings: entries).files(for: model).count == files.count)
  #expect(throws: Problem.self) {
    _ = try Snapshot(sha: model.revision, siblings: Array(entries.dropLast())).files(for: model)
  }
  let remote = CatalogModel.remote(
    owner: model.organization, name: model.repositoryName, revision: model.revision,
    files: Set(files))
  #expect(remote.id == model.id)
}

@Test func gemmaRequiresVerifiedWeightsAndImageEncoder() throws {
  let model = CatalogModel.gemma
  #expect(CatalogModel.all.contains { $0.id == model.id })
  let files = CatalogModel.gemmaSizes.map {
    Snapshot.File(
      rfilename: $0.key, size: $0.value, lfs: .init(sha256: String(repeating: "a", count: 64)))
  }
  #expect(try Snapshot(sha: model.revision, siblings: files).files(for: model).count == 2)
  for file in files {
    #expect(throws: Problem.self) {
      _ = try Snapshot(sha: model.revision, siblings: [file]).files(for: model)
    }
    let unverified = files.map {
      $0.rfilename == file.rfilename
        ? Snapshot.File(rfilename: $0.rfilename, size: $0.size, lfs: nil) : $0
    }
    #expect(throws: Problem.self) {
      _ = try Snapshot(sha: model.revision, siblings: unverified).files(for: model)
    }
  }
  let info = Data(
    #"{"data":[{"id":"gemma","architecture":{"input_modalities":["text","image"]}}]}"#.utf8)
  #expect(try JSONDecoder().decode(ServerModels.self, from: info).supportsImages("gemma"))
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INFERRAX_GEMMA_TEST_MODEL"] != nil))
@MainActor func gemmaImageChat() async throws {
  let env = ProcessInfo.processInfo.environment
  let folder = URL(fileURLWithPath: try #require(env["INFERRAX_GEMMA_TEST_MODEL"]))
  let binary = URL(fileURLWithPath: try #require(env["INFERRAX_GEMMA_TEST_BINARY"]))
  let model = try LocalModel(folder: folder)
  let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: file) }
  let space = Workspace(historyURL: file)
  defer { space.quit() }
  space.selected = model
  space.config = Configuration(
    port: Int(env["INFERRAX_GEMMA_TEST_PORT"] ?? "") ?? 49180, context: 4096, maxTokens: 64)
  #expect(space.canAttach)
  try await space.engine.start(space.config, model: model, binary: binary)
  #expect(space.engine.supportsImages)
  let icon = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent().appending(
      path: "Assets/InferraxUI.png")
  space.attachments = [try ChatImage(url: icon)]
  space.draft = "What is the main color of the logo in this image? Answer with one color."
  space.send()
  await space.task?.value
  #expect(space.error == nil)
  let answer = try #require(space.conversation.messages.last)
  #expect(answer.role == "assistant")
  #expect(answer.hasAnswer)
  #expect((answer.promptTokens ?? 0) > 200)
  #expect(answer.content.localizedCaseInsensitiveContains("blue"))
  #expect(space.history.first?.messages.first?.images?.count == 1)
}

@Test @MainActor func migratePreviousBundlePreferencesOnce() throws {
  let old = UUID().uuidString
  let new = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: new))
  defer {
    defaults.removePersistentDomain(forName: old)
    defaults.removePersistentDomain(forName: new)
  }
  let config = try JSONEncoder().encode(Configuration(maxTokens: 2048, instructions: "Example"))
  defaults.setPersistentDomain(
    [
      "configuration": config, "imports": ["/models/test"], "model": "previous", "unrelated": true,
    ], forName: old)
  defaults.set("current", forKey: "model")
  Application.migratePreferences(into: defaults, from: old)
  #expect(defaults.data(forKey: "configuration") == config)
  #expect(defaults.stringArray(forKey: "imports") == ["/models/test"])
  #expect(defaults.string(forKey: "model") == "current")
  #expect(defaults.object(forKey: "unrelated") == nil)
  #expect(defaults.persistentDomain(forName: old)?["model"] as? String == "previous")
  defaults.removeObject(forKey: "imports")
  Application.migratePreferences(into: defaults, from: old)
  #expect(defaults.object(forKey: "imports") == nil)
}
