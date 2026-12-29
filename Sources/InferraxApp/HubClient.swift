import Foundation

/// One public Hugging Face lookup or installation. Chat uses a separate loopback-only session.
final class HubClient: Sendable {
  private let session: URLSession

  init(configuration: URLSessionConfiguration = .ephemeral) {
    session = URLSession(configuration: configuration)
  }

  deinit { session.invalidateAndCancel() }

  func metadata(_ url: URL) async throws -> Data {
    let temp = try await fetch(url, timeout: 20)
    defer { try? FileManager.default.removeItem(at: temp) }
    guard let size = try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 16_777_216
    else { throw Problem("The model metadata is too large to inspect.") }
    return try Data(contentsOf: temp)
  }

  func download(_ url: URL, progress: @escaping @Sendable (Int64) -> Void) async throws -> URL {
    let meter = Task {
      while !Task.isCancelled {
        if let task = await session.allTasks.first, !Task.isCancelled {
          progress(task.countOfBytesReceived)
        }
        try await Task.sleep(for: .milliseconds(200))
      }
    }
    defer { meter.cancel() }
    return try await fetch(url, timeout: 60)
  }

  private func fetch(_ url: URL, timeout: TimeInterval) async throws -> URL {
    try Task.checkCancellation()
    guard url.scheme == "https", url.host == "huggingface.co" else { throw URLError(.badURL) }
    let request = URLRequest(url: url, timeoutInterval: timeout)
    let (temp, response): (URL, URLResponse)
    do {
      (temp, response) = try await session.download(for: request)
    } catch let error as URLError
      where [
        .timedOut, .cannotConnectToHost, .notConnectedToInternet,
        .cannotFindHost,
      ].contains(error.code)
    {
      throw Problem(
        "Couldn’t reach Hugging Face. Check your connection and firewall access for Inferrax UI, or use Add folder for a local model."
      )
    }
    let status = (response as? HTTPURLResponse)?.statusCode
    guard status == 200, response.url?.scheme == "https" else {
      try? FileManager.default.removeItem(at: temp)
      if status == 401 || status == 403 || status == 404 {
        throw Problem(
          "Couldn’t read this public model. Check the link or use Add folder for a private model.")
      }
      throw Problem(
        "Hugging Face could not supply this model (HTTP \(status ?? 0)). Try again later.")
    }
    return temp
  }
}
