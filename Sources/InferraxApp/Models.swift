import CryptoKit
import Foundation

struct Problem: LocalizedError {
  let errorDescription: String?
  init(_ message: String) { errorDescription = message }
}

struct LocalModel: Identifiable, Equatable, Sendable {
  let folder: URL
  let architecture: String
  let supportsDFlash: Bool
  let bytes: Int64
  let limit: Int?
  var id: String { folder.path }
  var name: String { folder.lastPathComponent }
  var title: String {
    name.replacingOccurrences(of: "-inferrax", with: "")
      .replacingOccurrences(of: "-4bit", with: "").replacingOccurrences(of: "-", with: " ")
  }

  static let library = URL.applicationSupportDirectory.appending(path: "Inferrax/Models")
  static let cache = FileManager.default.homeDirectoryForCurrentUser.appending(
    path: ".cache/inferrax/models")

  static func scan(_ extra: [String]) -> [LocalModel] {
    var paths = Set(extra)
    for root in [library, cache] {
      let dirs = try? FileManager.default.contentsOfDirectory(
        at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
      for dir in dirs ?? [] { paths.insert(dir.path) }
    }
    return paths.sorted().compactMap { try? LocalModel(folder: URL(fileURLWithPath: $0)) }
  }

  struct Index: Decodable { let weight_map: [String: String] }

  static func supportedType(_ text: [String: Any]?) throws -> String {
    let type = text?["model_type"] as? String ?? ""
    guard
      [
        "qwen3_5_text", "qwen3_5_moe_text", "qwen3_5", "qwen3_5_moe", "qwen3_next",
        "qwen4_moe_text", "mistral_large5",
      ].contains(type)
    else {
      throw Problem(
        "Unsupported model. Choose a Qwen3.5, Qwen3-Next, Qwen4 MoE or Mistral Large 5 MLX checkpoint."
      )
    }
    return type
  }

  init(folder: URL) throws {
    self.folder = folder
    let config =
      try JSONSerialization.jsonObject(
        with: Data(contentsOf: folder.appending(path: "config.json"))) as? [String: Any]
    let text = config?["text_config"] as? [String: Any] ?? config
    let type = try Self.supportedType(text)
    architecture = type
    supportsDFlash =
      type == "qwen4_moe_text" && text?["hidden_size"] as? Int == 2048
      && text?["num_hidden_layers"] as? Int == 40 && text?["vocab_size"] as? Int == 248320
      && text?["num_experts"] as? Int == 256
    limit = text?["max_position_embeddings"] as? Int
    let index = folder.appending(path: "model.safetensors.index.json")
    var names: Set<String> = ["model.safetensors"]
    if FileManager.default.fileExists(atPath: index.path) {
      names = Set(
        try JSONDecoder().decode(Index.self, from: Data(contentsOf: index)).weight_map.values)
    }
    guard !names.isEmpty, names.allSatisfy({ !$0.contains("/") && $0.hasSuffix(".safetensors") })
    else {
      throw Problem("This checkpoint has an invalid weight index.")
    }
    var total: Int64 = 0
    for name in names.union(["tokenizer.json"]) {
      let info = try folder.appending(path: name).resourceValues(forKeys: [
        .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
      ])
      guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize,
        size > 0
      else {
        throw Problem("Choose a complete checkpoint with regular files. Check \(name).")
      }
      total += Int64(size)
    }
    bytes = total
  }
}

struct CatalogModel: Identifiable, Sendable {
  let size: String
  let revision: String
  var downloadSize: String
  var isDraft = false
  struct Repository: Sendable {
    let owner: String
    let name: String
    let files: Set<String>
  }
  var repository: Repository?
  var organization: String { repository?.owner ?? (isDraft ? "RadixArk" : "mlx-community") }
  static let draft = CatalogModel(
    size: "35B", revision: "162f0a55c9d0649a91eaf7d4514df15f6c5c95c8", downloadSize: "790 MB",
    isDraft: true)
  var folder: URL { LocalModel.library.appending(path: id) }
  var id: String {
    if let repository {
      if repository.owner == "mlx-community", Self.all.contains(where: { $0.id == repository.name })
      {
        return repository.name
      }
      return "\(repository.owner)--\(repository.name)"
    }
    return isDraft ? "Qwen4-35B-A3B-Dflash2" : "Qwen3.5-\(size)-4bit"
  }
  var title: String { repository?.name ?? (isDraft ? "DFlash2" : "Qwen3.5 \(size)") }
  var url: URL { URL(string: "https://huggingface.co/\(organization)/\(repository?.name ?? id)")! }

  static let all = [
    CatalogModel(
      size: "0.8B", revision: "da28692b5f139cb0ec58a356b437486b7dac7462", downloadSize: "645 MB"),
    CatalogModel(
      size: "2B", revision: "674aaa7240b91e8012fcad5d791b7dfe5ba90207", downloadSize: "1.74 GB"),
    CatalogModel(
      size: "4B", revision: "0e7ffd5c629ef7719d4cbc04069232580bfa9d9c", downloadSize: "3.05 GB"),
  ]
}

struct Snapshot: Decodable {
  struct File: Decodable {
    struct LFS: Decodable { let sha256: String }
    let rfilename: String
    let size: Int64
    let lfs: LFS?
  }
  let sha: String
  let siblings: [File]

  func files(for model: CatalogModel) throws -> [File] {
    let standard =
      model.isDraft
      ? ["config.json", "model.safetensors"]
      : [
        "config.json", "tokenizer.json", "tokenizer_config.json", "model.safetensors.index.json",
        "model.safetensors",
      ]
    let required = model.repository?.files ?? Set(standard)
    let files = siblings.filter { required.contains($0.rfilename) }
    guard sha == model.revision, files.count == required.count,
      Set(files.map(\.rfilename)) == Set(required),
      files.allSatisfy({ $0.size > 0 && $0.size < 64_000_000_000 }),
      files.contains(where: { $0.rfilename.hasSuffix(".safetensors") }),
      files.allSatisfy({ !$0.rfilename.hasSuffix(".safetensors") || $0.lfs != nil })
    else {
      throw Problem("The model files differ from the expected release. Check for an app update.")
    }
    return files.sorted { $0.size < $1.size }
  }
}

enum Downloader {
  static func install(
    _ model: CatalogModel, in root: URL = LocalModel.library,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> URL {
    let api = URL(
      string:
        "https://huggingface.co/api/models/\(model.organization)/\(model.repository?.name ?? model.id)/revision/\(model.revision)?blobs=true"
    )!
    let session = URLSession(configuration: .ephemeral)
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(for: URLRequest(url: api, timeoutInterval: 15))
    try check(response)
    let files = try JSONDecoder().decode(Snapshot.self, from: data).files(for: model)
    let total = files.reduce(Int64(0)) { $0 + $1.size }
    let fm = FileManager.default
    let destination = root.appending(path: model.id)
    let staging = root.appending(path: ".\(UUID().uuidString)")
    try fm.createDirectory(at: staging, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: staging) }
    if let available = try staging.resourceValues(forKeys: [.volumeAvailableCapacityKey])
      .volumeAvailableCapacity,
      available < total + 100_000_000
    {
      throw Problem("Free up at least \(model.downloadSize) before downloading.")
    }

    var completed: Int64 = 0
    for file in files {
      try Task.checkCancellation()
      let source = model.url.appending(path: "resolve/\(model.revision)/\(file.rfilename)")
      let meter = Task { [completed] in
        while !Task.isCancelled {
          let tasks = await session.allTasks
          if let task = tasks.first, !Task.isCancelled {
            progress(Double(completed + task.countOfBytesReceived) / Double(total))
          }
          try? await Task.sleep(for: .milliseconds(200))
        }
      }
      defer { meter.cancel() }
      let (temp, response) = try await session.download(from: source)
      meter.cancel()
      progress(Double(completed + file.size) / Double(total))
      defer { try? fm.removeItem(at: temp) }
      try check(response)
      guard try temp.resourceValues(forKeys: [.fileSizeKey]).fileSize == Int(file.size) else {
        throw Problem("Incomplete download of \(file.rfilename). Try again.")
      }
      if let hash = file.lfs?.sha256 {
        let input = try FileHandle(forReadingFrom: temp)
        defer { try? input.close() }
        var digest = SHA256()
        while let chunk = try input.read(upToCount: 4_194_304), !chunk.isEmpty {
          try Task.checkCancellation()
          digest.update(data: chunk)
        }
        guard digest.finalize().map({ String(format: "%02x", $0) }).joined() == hash else {
          throw Problem("The download failed verification. Try again.")
        }
      }
      try fm.moveItem(at: temp, to: staging.appending(path: file.rfilename))
      completed += file.size
    }
    if model.isDraft {
      let config =
        try JSONSerialization.jsonObject(
          with: Data(contentsOf: staging.appending(path: "config.json"))) as? [String: Any]
      guard config?["dflash_config"] is [String: Any] else {
        throw Problem("Invalid DFlash2 configuration.")
      }
    } else {
      _ = try LocalModel(folder: staging)
    }
    try Task.checkCancellation()
    try fm.moveItem(at: staging, to: destination)
    return destination
  }

  private static func check(_ response: URLResponse) throws {
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      throw Problem(
        "Hugging Face could not supply this model (HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)). Try again later."
      )
    }
  }
}
