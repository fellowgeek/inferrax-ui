import Foundation

/// The running server can differ from the edited settings until the current reply ends.
struct TelemetrySource: Hashable {
  let address: String
  let model: String
  let context: Int

  func snapshot() async throws -> Telemetry {
    let request = URLRequest(
      url: URL(string: "\(address)/telemetry")!, cachePolicy: .reloadIgnoringLocalCacheData,
      timeoutInterval: 2)
    let (data, response) = try await Engine.session.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw URLError(.badServerResponse)
    }
    return try decode(data)
  }

  func decode(_ data: Data) throws -> Telemetry {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    let result = try decoder.decode(Telemetry.self, from: data)
    guard result.model == model, result.maxModelLen == context else {
      throw URLError(.badServerResponse)
    }
    return result
  }
}

/// The helper's dashboard contains request metadata only, including for other local clients.
struct Telemetry: Decodable {
  let model: String
  let maxModelLen: Int
  let version: String
  let metal: String
  let created: Int
  let quant: String
  let actQuant: String
  let kv: String
  let specFormat: String?
  let concurrency: Int
  let expertBudgetBytes: Int
  let tpsHistory: [Double]
  let memGibHistory: [Double]
  let peakTps: Double
  let sample: Sample

  // Match the terminal HUD's average over active samples in the rolling window.
  var averageTps: Double? {
    let active = tpsHistory.filter { $0 > 0.5 }
    return active.isEmpty ? nil : active.reduce(0, +) / Double(active.count)
  }

  var speculation: String {
    guard let specFormat else { return "Off" }
    return specFormat.hasPrefix("mtp") ? "MTP" : "DFlash2"
  }

  struct Sample: Decodable {
    let activeRequests: Int
    let totalRequests: Int
    let totalTokensGenerated: Int
    let prefixCapacity: Int
    let prefixEntries: Int
    let prefixCachedTokens: Int
    let draftVerified: Int
    let draftAccepted: Int
    let expertResidentBytes: Int
    let expertHits: Int
    let expertMisses: Int
    let sharedCacheBytes: Int
    let physFootprintBytes: Int
    let physFootprintPeakBytes: Int
    let inFlight: [Request]
    let recent: [Request]

    var requests: [Request] { inFlight + recent.reversed() }
    var firstTokenTimes: [Double] { recent.compactMap(\.ttftMs) }
  }

  struct Request: Decodable {
    let clock: String?
    let status: Int?
    let path: String
    let stream: Bool
    let promptTokens: Int
    let cachedTokens: Int
    let outputTokens: Int
    let elapsedMs: Double
    let ttftMs: Double?
    let liveTokS: Double?
    let tokS: Double?
    let usedThinking: Bool?
    let usedTools: Bool?
  }
}
