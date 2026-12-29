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
  let hasBundledDraft: Bool
  let bytes: Int64
  let limit: Int?
  var id: String { folder.path }
  var name: String { folder.lastPathComponent }
  var usesGemma: Bool { architecture == "gemma3" }
  var title: String {
    if usesGemma { return CatalogModel.gemma.title }
    if name == CatalogModel.qwen4.id { return CatalogModel.qwen4.title + " (MLX)" }
    if let item = CatalogModel.inferrax.first(where: { $0.id == name }) {
      return item.title + " (RAX)"
    }
    return name.replacingOccurrences(of: "-inferrax", with: "")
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

  static func supportedType(_ text: [String: Any]?, rax: Bool = false) throws -> String {
    let type = text?["model_type"] as? String ?? ""
    if rax
      && [
        "muse_glimmer", "muse_glimmer_text", "inkling2", "inkling2_text", "inkling2_loop",
        "inkling2_loop_text", "deepseek_v41", "deepseek_v41_text",
      ].contains(type)
    {
      return type
    }
    guard
      [
        "qwen3_5_text", "qwen3_5_moe_text", "qwen3_5", "qwen3_5_moe", "qwen3_next",
        "qwen4_moe_text", "mistral_large5",
      ].contains(type)
    else {
      throw Problem(
        "Unsupported model. Choose an Inferrax RAX model or a supported Qwen or Mistral MLX checkpoint."
      )
    }
    return type
  }

  init(folder: URL) throws {
    self.folder = folder
    if FileManager.default.fileExists(
      atPath: folder.appending(path: CatalogModel.gemmaWeights).path)
    {
      architecture = "gemma3"
      supportsDFlash = false
      hasBundledDraft = false
      limit = 131072
      var total: Int64 = 0
      for (filename, expected) in CatalogModel.gemmaSizes {
        let url = folder.appending(path: filename)
        let info = try url.resourceValues(forKeys: [
          .isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey,
        ])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
          info.fileSize == Int(expected)
        else {
          throw Problem("Incomplete Gemma 3 download. Check both the model and image encoder.")
        }
        total += expected
      }
      bytes = total
      return
    }
    let config =
      try JSONSerialization.jsonObject(
        with: Data(contentsOf: folder.appending(path: "config.json"))) as? [String: Any]
    let text = config?["text_config"] as? [String: Any] ?? config
    let manifestURL = folder.appending(path: RAXManifest.filename)
    let isRAX = FileManager.default.fileExists(atPath: manifestURL.path)
    let type = try Self.supportedType(text, rax: isRAX)
    architecture = type
    limit = text?["max_position_embeddings"] as? Int ?? text?["model_max_length"] as? Int
    if isRAX {
      let manifest = try JSONDecoder().decode(RAXManifest.self, from: Data(contentsOf: manifestURL))
      let files = try manifest.files(for: type)
      for directory in ["draft", "engram"]
      where files.contains(where: { $0.hasPrefix(directory + "/") }) {
        let info = try folder.appending(path: directory).resourceValues(forKeys: [
          .isDirectoryKey, .isSymbolicLinkKey,
        ])
        guard info.isDirectory == true, info.isSymbolicLink != true else {
          throw Problem("Choose a RAX folder with a local \(directory) directory.")
        }
      }
      let sizes = try Self.fileSizes(files, in: folder)
      try manifest.checkSizes(sizes)
      bytes = sizes.values.reduce(0, +)
      hasBundledDraft = files.isSuperset(of: RAXManifest.draft)
      supportsDFlash = hasBundledDraft
      return
    }
    hasBundledDraft = false
    supportsDFlash =
      type == "qwen4_moe_text" && text?["hidden_size"] as? Int == 2048
      && text?["num_hidden_layers"] as? Int == 40 && text?["vocab_size"] as? Int == 248320
      && text?["num_experts"] as? Int == 256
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
    bytes = try Self.fileSizes(names.union(["tokenizer.json"]), in: folder).values.reduce(0, +)
  }

  private static func fileSizes(_ names: Set<String>, in folder: URL) throws -> [String: Int64] {
    var sizes: [String: Int64] = [:]
    for name in names {
      let info = try folder.appending(path: name).resourceValues(forKeys: [
        .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
      ])
      guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize,
        size > 0
      else {
        throw Problem("Choose a complete checkpoint with regular files. Check \(name).")
      }
      sizes[name] = Int64(size)
    }
    return sizes
  }
}

struct CatalogModel: Identifiable, Sendable {
  let id: String
  let title: String
  let hint: String
  let revision: String
  var downloadSize: String
  let organization: String
  let repositoryName: String
  let files: Set<String>
  var isDraft = false
  var folder: URL { LocalModel.library.appending(path: id) }
  var url: URL { URL(string: "https://huggingface.co/\(organization)/\(repositoryName)")! }
  var revisionURL: URL {
    URL(
      string:
        "https://huggingface.co/api/models/\(organization)/\(repositoryName)/revision/\(revision)?blobs=true"
    )!
  }

  private static let mlxFiles: Set<String> = [
    "config.json", "tokenizer.json", "tokenizer_config.json", "model.safetensors.index.json",
  ]

  private static func qwen35(
    _ size: String, _ hint: String, _ revision: String, _ downloadSize: String
  ) -> Self {
    let name = "Qwen3.5-\(size)-4bit"
    return Self(
      id: name, title: "Qwen3.5 \(size)", hint: hint, revision: revision,
      downloadSize: downloadSize, organization: "mlx-community", repositoryName: name,
      files: mlxFiles.union(["model.safetensors"]))
  }

  static let draft = CatalogModel(
    id: "Qwen4-35B-A3B-Dflash2", title: "DFlash2", hint: "Draft model",
    revision: "162f0a55c9d0649a91eaf7d4514df15f6c5c95c8", downloadSize: "790 MB",
    organization: "RadixArk", repositoryName: "Qwen4-35B-A3B-Dflash2",
    files: ["config.json", "model.safetensors"], isDraft: true)

  static let qwen4 = CatalogModel(
    id: "Qwen4-35B-A3B-MLX-4bit", title: "Qwen4 35B A3B", hint: "MLX · Optional DFlash2",
    revision: "6a3a6ed7b4200b658fb10b690d869272e93cb598", downloadSize: "32.15 GB",
    organization: "lmstudio-community", repositoryName: "Qwen4-35B-A3B-MLX-4bit",
    files: mlxFiles.union(["generation_config.json", "chat_template.jinja"])
      .union((1...7).map { "model-0000\($0)-of-00007.safetensors" }))

  static let gemmaWeights = "gemma-3-4b-it-Q4_K_M.gguf"
  static let gemmaProjector = "mmproj-model-f16.gguf"
  static let gemmaSizes: [String: Int64] = [
    gemmaWeights: 2_489_757_856, gemmaProjector: 851_251_104,
  ]
  static let gemma = CatalogModel(
    id: "Gemma-3-4B-IT-Q4_K_M", title: "Gemma 3 4B", hint: "Text and images",
    revision: "d0976223747697cb51e056d85c532013931fe52e", downloadSize: "3.34 GB",
    organization: "ggml-org", repositoryName: "gemma-3-4b-it-GGUF", files: Set(gemmaSizes.keys))

  static let builtIn: [CatalogModel] = [
    qwen35("0.8B", "Smallest download", "da28692b5f139cb0ec58a356b437486b7dac7462", "645 MB"),
    qwen35("2B", "Good starting point", "674aaa7240b91e8012fcad5d791b7dfe5ba90207", "1.74 GB"),
    qwen35(
      "4B", "More capable, uses more memory", "0e7ffd5c629ef7719d4cbc04069232580bfa9d9c", "3.05 GB"),
    gemma, qwen4,
  ]

  static let all = builtIn + inferrax

  static func known(owner: String, name: String) -> Self? {
    all.first {
      $0.organization.caseInsensitiveCompare(owner) == .orderedSame
        && $0.repositoryName.caseInsensitiveCompare(name) == .orderedSame
    }
  }

  static func remote(owner: String, name: String, revision: String, files: Set<String>) -> Self {
    let known = known(owner: owner, name: name)
    return Self(
      id: known?.id ?? "\(owner)--\(name)", title: name, hint: owner, revision: revision,
      downloadSize: "", organization: owner, repositoryName: name, files: files)
  }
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
    let required = model.files
    let isRAX = required.contains(RAXManifest.filename)
    func isWeight(_ name: String) -> Bool {
      name.hasSuffix(".safetensors") || name.hasSuffix(".gguf") || name.hasSuffix(".rax")
    }
    let files = siblings.filter { required.contains($0.rfilename) }
    guard sha == model.revision, files.count == required.count,
      Set(files.map(\.rfilename)) == Set(required),
      files.allSatisfy({
        let name = $0.rfilename
        let isTable = isRAX && RAXManifest.engram.contains(name) && name.hasPrefix("engram/model-")
        let limit: Int64 = isTable ? 128_000_000_000 : 64_000_000_000
        let safePath =
          name.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]*/) != nil
          || (isRAX && (RAXManifest.draft.contains(name) || RAXManifest.engram.contains(name)))
        return safePath && $0.size > 0 && $0.size < limit
      }),
      files.contains(where: { isRAX ? $0.rfilename.hasSuffix(".rax") : isWeight($0.rfilename) }),
      files.allSatisfy({
        !isWeight($0.rfilename) || $0.lfs?.sha256.wholeMatch(of: /[0-9a-f]{64}/) != nil
      })
    else {
      throw Problem("The model files differ from the expected release. Check for an app update.")
    }
    return files.sorted { $0.size < $1.size }
  }
}

enum Downloader {
  static func install(
    _ model: CatalogModel, in root: URL = LocalModel.library,
    configuration: URLSessionConfiguration = .ephemeral,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws -> URL {
    let hub = HubClient(configuration: configuration)
    let data = try await hub.metadata(model.revisionURL)
    let files = try JSONDecoder().decode(Snapshot.self, from: data).files(for: model)
    let total = files.reduce(Int64(0)) { $0 + $1.size }
    let fm = FileManager.default
    let destination = root.appending(path: model.id)
    guard !fm.fileExists(atPath: destination.path) else {
      throw Problem(
        "This model folder already exists. Check it in Finder before downloading again.")
    }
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
      let temp = try await hub.download(source) { [completed] received in
        progress(Double(completed + received) / Double(total))
      }
      progress(Double(completed + file.size) / Double(total))
      defer { try? fm.removeItem(at: temp) }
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
      let target = staging.appending(path: file.rfilename)
      try fm.createDirectory(
        at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
      try fm.moveItem(at: temp, to: target)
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
}
