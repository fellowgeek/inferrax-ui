import Foundation

struct Message: Identifiable, Codable {
  var id = UUID()
  let role: String
  var content: String
  var images: [ChatImage]?
  var reasoning = ""
  var model: String?
  var tokens: Int?
  var tokensPerSecond: Double?
  var limited = false
  var promptTokens: Int?
  var contextLimit: Int?
  var replyLimit: Int?
  var estimatedTokens: Int?
  var usedThinking: Bool?

  var hasAnswer: Bool { content.contains { !$0.isWhitespace } }
  var usedContext: Int? {
    guard let promptTokens else { return nil }
    return promptTokens + (tokens ?? estimatedTokens ?? 0)
  }
}

struct Conversation: Identifiable, Codable {
  var id = UUID()
  var messages: [Message] = []
  var updated = Date()
  var title: String {
    guard let first = messages.first else { return "New chat" }
    return first.hasAnswer ? String(first.content.prefix(80)) : "Image"
  }
}

struct Event: Decodable {
  struct Choice: Decodable {
    struct Delta: Decodable {
      let content: String?
      let reasoning_content: String?
    }
    let delta: Delta
    let finish_reason: String?
  }
  struct Usage: Decodable {
    let completion_tokens: Int
    let prompt_tokens: Int?
  }
  struct Failure: Decodable { let message: String }
  let choices: [Choice]?
  let usage: Usage?
  let error: Failure?
}

struct ReplyStream {
  private var firstOutput: ContinuousClock.Instant?
  private var outputEvents = 0
  private var lastEstimate: ContinuousClock.Instant?

  mutating func parse(
    _ line: String, into message: inout Message,
    at now: ContinuousClock.Instant = .now
  ) throws -> Bool {
    guard line.hasPrefix("data:") else { return false }
    let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
    if payload == "[DONE]" { return true }
    let event = try JSONDecoder().decode(Event.self, from: Data(payload.utf8))
    if let error = event.error { throw Problem(error.message) }
    if let choice = event.choices?.first {
      let content = choice.delta.content ?? ""
      let reasoning = choice.delta.reasoning_content ?? ""
      message.content += content
      message.reasoning += reasoning
      if choice.finish_reason == "length" { message.limited = true }
      // Inferrax can buffer UTF-8 and template markers across multiple tokens.
      // Nonempty deltas give a live estimate until the usage event arrives.
      if !content.isEmpty || !reasoning.isEmpty {
        outputEvents += 1
        message.estimatedTokens = outputEvents
        if firstOutput == nil { firstOutput = now }
        if let last = lastEstimate ?? firstOutput, now - last >= .milliseconds(250) {
          message.tokensPerSecond = rate(count: outputEvents, at: now)
          lastEstimate = now
        }
      }
    }
    if let usage = event.usage {
      message.tokens = usage.completion_tokens
      message.estimatedTokens = nil
      message.promptTokens = usage.prompt_tokens ?? message.promptTokens
      message.tokensPerSecond = rate(count: usage.completion_tokens, at: now)
    }
    return false
  }

  private func rate(count: Int, at now: ContinuousClock.Instant) -> Double? {
    guard let firstOutput, count > 1 else { return nil }
    let elapsed = now - firstOutput
    guard elapsed >= .milliseconds(1) else { return nil }
    // The first token has already arrived when the decode timer starts.
    return Double(count - 1) / (elapsed / .seconds(1))
  }
}

enum Chat {
  static func request(
    _ history: [Message], model: String, config: Configuration, supportsImages: Bool = false
  ) throws
    -> URLRequest
  {
    var messages: [[String: Any]] = []
    for message in history {
      if let images = message.images, !images.isEmpty {
        guard supportsImages else {
          throw Problem(
            "This chat contains images. Connect a model with image support or start a new chat.")
        }
        var parts: [[String: Any]] = images.map {
          [
            "type": "image_url",
            "image_url": ["url": "data:image/jpeg;base64,\($0.jpeg.base64EncodedString())"],
          ]
        }
        if message.hasAnswer { parts.append(["type": "text", "text": message.content]) }
        messages.append(["role": message.role, "content": parts])
      } else if message.hasAnswer {
        messages.append(["role": message.role, "content": message.content])
      }
    }
    if !config.instructions.isEmpty {
      messages.insert(["role": "system", "content": config.instructions], at: 0)
    }
    var body: [String: Any] = [
      "model": model, "messages": messages, "stream": true,
      "enable_thinking": config.thinking, "max_tokens": config.replyBudget,
      "stream_options": ["include_usage": true],
    ]
    if let options = config.decoding, options.sampling {
      try options.validate()
      body["temperature"] = options.temperature
      body["top_p"] = options.topP
      body["top_k"] = options.topK
      if let seed = options.seed { body["seed"] = seed }
    } else {
      body["temperature"] = 0
    }
    var request = URLRequest(url: URL(string: "\(config.address)/v1/chat/completions")!)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let payload = try JSONSerialization.data(withJSONObject: body, options: .withoutEscapingSlashes)
    guard payload.count <= 32 * 1024 * 1024 else {
      throw Problem(
        "This conversation exceeds the server’s 32 MB request limit. Start a new chat with fewer images."
      )
    }
    request.httpBody = payload
    return request
  }

  // Both inference and counting use the same message renderer in Inferrax.
  static func countPrompt(_ request: URLRequest, session: URLSession) async throws -> Int {
    struct Count: Decodable { let input_tokens: Int }
    var counter = request
    guard let base = request.url?.deletingLastPathComponent().deletingLastPathComponent() else {
      throw URLError(.badURL)
    }
    counter.url = base.appending(path: "messages/count_tokens")
    counter.timeoutInterval = 8
    let (data, response) = try await session.data(for: counter)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw URLError(.badServerResponse)
    }
    return try JSONDecoder().decode(Count.self, from: data).input_tokens
  }

  static func stream(
    _ request: URLRequest, model: String, session: URLSession,
    initial: Message? = nil,
    update: @MainActor @Sendable (Message) -> Void
  ) async throws {
    let (bytes, response) = try await session.bytes(for: request)
    defer { bytes.task.cancel() }
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      var data = Data()
      for try await byte in bytes {
        data.append(byte)
        if data.count > 16384 { break }
      }
      let error = try? JSONDecoder().decode(Event.self, from: data)
      throw Problem(
        error?.error?.message
          ?? "The engine rejected this request. Try a new chat or a larger context.")
    }
    var message = initial ?? Message(role: "assistant", content: "", model: model)
    var stream = ReplyStream()
    var last = ContinuousClock.now
    for try await line in bytes.lines {
      try Task.checkCancellation()
      let done = try stream.parse(line, into: &message)
      if done {
        message.content = message.content.trimmingCharacters(in: .newlines)
        message.reasoning = message.reasoning.trimmingCharacters(in: .whitespacesAndNewlines)
      }
      if done || last.duration(to: .now) > .milliseconds(45) {
        await update(message)
        last = .now
      }
      if done {
        guard message.hasAnswer || message.limited || !message.reasoning.isEmpty else {
          throw Problem("No answer was returned. Try a larger reply limit or turn off thinking.")
        }
        return
      }
    }
    throw Problem("The stream ended early. Check the server and try again.")
  }
}
