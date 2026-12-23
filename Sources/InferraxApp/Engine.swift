import Foundation
import Observation

enum AppAppearance: String, Codable, CaseIterable {
  case system = "System"
  case light = "Light"
  case dark = "Dark"
}

struct DecodingOptions: Equatable, Codable {
  var sampling = false
  var temperature = 0.8
  var topP = 0.95
  var topK = 40
  var seed: Int64?

  func validate() throws {
    guard sampling else { return }
    guard temperature > 0 && temperature <= 2, topP > 0 && topP <= 1,
      (0...256).contains(topK)
    else {
      throw Problem(
        "Use temperature above 0 through 2, top P above 0 through 1, and top K from 0 through 256.")
    }
  }
}

struct Configuration: Equatable, Codable {
  var port = 18085
  var context = 65536
  var maxTokens = 2048
  var instructions = ""
  var thinking = false
  var useDFlash: Bool?
  var decoding: DecodingOptions?
  var appearance: AppAppearance?

  func usesDraft(_ model: LocalModel) -> Bool {
    model.supportsDFlash && useDFlash == true
  }
  var address: String { "http://127.0.0.1:\(port)" }

  func arguments(_ model: LocalModel) -> [String] {
    var args = [
      "serve", model.id, "--host", "127.0.0.1", "--port", String(port),
      "--max-model-len", String(context), "--cc", "1", "--thinking", "off", "--plain",
    ]
    if usesDraft(model) {
      args += ["--draft", CatalogModel.draft.folder.path, "--draft-format", "mxfp4"]
    }
    return args
  }

  func validate(_ model: LocalModel?) throws {
    try decoding?.validate()
    guard (1...65535).contains(port) else { throw Problem("Enter a port between 1 and 65535.") }
    let maximum = min(model?.limit ?? 131072, 131072)
    guard context >= 1024, context <= maximum else {
      throw Problem("Choose a context between 1,024 and \(maximum.formatted()) tokens.")
    }
    guard maxTokens > 0, maxTokens <= 65536, maxTokens < context else {
      throw Problem("Choose a reply limit below the context length and at most 65,536 tokens.")
    }
  }
}

struct Health: Decodable {
  let engine: String
  let model: String
  let max_model_len: Int
  let status: String
  struct Memory: Decodable {
    let phys_footprint_bytes: Int64
    let phys_footprint_peak_bytes: Int64?
  }
  struct Speculation: Decodable {
    let enabled: Bool
    let format: String?
  }
  let memory: Memory?
  let speculative: Speculation?
  let supports_sampling: Bool?
}

// Local chat requests must stay on the configured loopback address.
private final class LocalOnly: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

@MainActor @Observable
final class Engine {
  enum Phase: String {
    case idle = "Stopped"
    case starting = "Starting…"
    case running = "Running"
    case external = "Connected"
  }
  private(set) var phase = Phase.idle
  private var process: Process?
  private var retiring: Process?
  private var monitor: Task<Void, Never>?
  private var active: Configuration?
  private var activeModel: LocalModel?
  var failure: String?
  private(set) var supportsSampling = false
  private(set) var memory: Health.Memory?
  private(set) var speculative: Health.Speculation?
  var ready: Bool { phase == .running || phase == .external }
  static let session: URLSession = {
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [:]
    config.timeoutIntervalForRequest = 300
    return URLSession(configuration: config, delegate: LocalOnly(), delegateQueue: nil)
  }()

  private func probe(_ config: Configuration, model: LocalModel) async throws -> Bool {
    let request = URLRequest(url: URL(string: "\(config.address)/health")!, timeoutInterval: 2)
    do {
      let (data, response) = try await Self.session.data(for: request)
      guard (response as? HTTPURLResponse)?.statusCode == 200,
        let health = try? JSONDecoder().decode(Health.self, from: data),
        health.engine == "inferrax", health.status == "ok",
        health.model == model.name, health.max_model_len == config.context
      else {
        throw Problem(
          "Port \(config.port) is serving a different model, context or service. Choose another port in API settings."
        )
      }
      try Task.checkCancellation()
      if config.usesDraft(model), health.speculative?.enabled != true {
        throw Problem(
          "A standard server is already running on this port. Choose another port or turn off DFlash2."
        )
      }
      supportsSampling = health.supports_sampling == true
      memory = health.memory
      speculative = health.speculative
      return true
    } catch let error as URLError where error.code == .cannotConnectToHost {
      return false
    }
  }

  func start(_ config: Configuration, model: LocalModel, binary: URL? = nil) async throws {
    try config.validate(model)
    if ready, activeModel == model, active?.port == config.port, active?.context == config.context,
      active?.usesDraft(model) == config.usesDraft(model),
      try await probe(config, model: model)
    {
      return
    }
    try Task.checkCancellation()
    stop()
    phase = .starting
    failure = nil
    active = config
    activeModel = model
    do {
      // Wait for the previous listener to release this port on restart.
      for _ in 0..<100 where retiring?.isRunning == true {
        try await Task.sleep(for: .milliseconds(50))
      }
      guard retiring?.isRunning != true else {
        throw Problem("The previous server is still stopping. Try again shortly.")
      }
      retiring = nil
      if try await probe(config, model: model) {
        try Task.checkCancellation()
        phase = .external
      } else {
        try Task.checkCancellation()
        guard let executable = binary ?? Bundle.main.url(forAuxiliaryExecutable: "inferrax-server")
        else {
          throw Problem("The bundled engine is missing. Rebuild or reinstall Inferrax UI.")
        }
        let child = Process()
        child.executableURL = executable
        child.arguments = config.arguments(model)
        child.currentDirectoryURL = model.folder
        child.standardInput = FileHandle.nullDevice
        let pipe = Pipe()
        let tail = LogTail()
        pipe.fileHandleForReading.readabilityHandler = { handle in
          let data = handle.availableData
          if data.isEmpty { handle.readabilityHandler = nil } else { tail.append(data) }
        }
        child.standardOutput = pipe
        child.standardError = pipe
        try child.run()
        process = child
        // The engine binds before it loads weights. A timeout while our own
        // child is alive is expected on larger checkpoints.
        let deadline = ContinuousClock.now.advanced(by: .seconds(120))
        while ContinuousClock.now < deadline {
          try await Task.sleep(for: .milliseconds(250))
          guard child.isRunning else {
            throw Problem("Couldn’t load \(model.title). \(tail.lastLine)")
          }
          let loaded: Bool
          do { loaded = try await probe(config, model: model) } catch let error as URLError
            where [.timedOut, .networkConnectionLost].contains(error.code)
          {
            continue
          }
          if loaded {
            try Task.checkCancellation()
            guard child.isRunning else {
              throw Problem("Engine exited during startup. Check the API port.")
            }
            phase = .running
            break
          }
        }
        guard ready else {
          throw Problem(
            "Loading took over two minutes. Check available memory or choose a smaller model.")
        }
      }
      monitor = Task { [weak self] in
        var missed = 0
        while !Task.isCancelled {
          try? await Task.sleep(for: .seconds(2))
          guard let self, !Task.isCancelled else { return }
          let exited = self.process?.isRunning == false
          let healthy = (try? await self.probe(config, model: model)) == true
          guard !Task.isCancelled else { return }
          missed = healthy ? 0 : missed + 1
          if !healthy { self.memory = nil }
          // A slow health poll must never terminate a live generation.
          if exited || (self.process == nil && missed >= 3) {
            self.stop()
            self.failure = "The server disconnected. Start it again or choose a different model."
            return
          }
        }
      }
    } catch {
      stop()
      throw error
    }
  }

  func stop() {
    monitor?.cancel()
    monitor = nil
    if let process, process.isRunning {
      process.terminate()
      retiring = process
    }
    process = nil
    active = nil
    activeModel = nil
    memory = nil
    supportsSampling = false
    speculative = nil
    phase = .idle
  }
}

private final class LogTail: @unchecked Sendable {
  private let lock = NSLock()
  private var buffer = Data()
  func append(_ data: Data) {
    lock.withLock {
      buffer.append(data)
      buffer = Data(buffer.suffix(4096))
    }
  }
  var lastLine: String {
    lock.withLock {
      let text = String(decoding: buffer, as: UTF8.self)
      return String(
        text.split(separator: "\n").last?.prefix(350)
          ?? "Check the checkpoint and available memory.")
    }
  }
}
