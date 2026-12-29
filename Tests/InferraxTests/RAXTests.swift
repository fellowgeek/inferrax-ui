import CryptoKit
import Foundation
import Testing

@testable import InferraxApp

@Test func inferraxCatalogAndAliases() async throws {
  let catalog = CatalogModel.inferrax
  #expect(catalog.count == 5)
  #expect(Set(CatalogModel.all.map(\.id)).count == CatalogModel.all.count)
  let url = "https://huggingface.co/Inferrax/Muse-Glimmer-1.5-30B-rax"
  let (owner, name) = try ModelLookup.repository(url)
  let muse = try #require(catalog.first { $0.url.absoluteString == url })
  #expect(try await ModelLookup.inspect(url).folder == muse.folder)
  #expect(try await ModelLookup.inspect("inferrax/" + name).revision == muse.revision)
  #expect(muse.files.filter { $0.hasSuffix(".rax") }.count == 5)
  #expect(muse.files.isSuperset(of: RAXManifest.draft))
  #expect(muse.downloadSize == "22.98 GB")
  let pasted = CatalogModel.remote(
    owner: owner.lowercased(), name: name, revision: muse.revision, files: muse.files)
  #expect(pasted.folder == muse.folder)
  #expect(CatalogModel.qwen4.folder != catalog.first { $0.id.contains("Qwen4") }?.folder)
  for item in catalog {
    #expect(item.revision.wholeMatch(of: /[0-9a-f]{40}/) != nil)
    let files = item.files.map {
      Snapshot.File(
        rfilename: $0, size: $0.hasPrefix("engram/model-") ? 101_535_150_936 : 123,
        lfs: .init(sha256: String(repeating: "a", count: 64)))
    }
    let snapshot = Snapshot(sha: item.revision, siblings: files)
    #expect(try snapshot.files(for: item).count == item.files.count)
    for file in files
    where file.rfilename.hasSuffix(".rax") || file.rfilename.hasSuffix(".safetensors") {
      let unverified = files.map {
        $0.rfilename == file.rfilename
          ? Snapshot.File(rfilename: $0.rfilename, size: $0.size, lfs: nil) : $0
      }
      #expect(throws: Problem.self) {
        _ = try Snapshot(sha: item.revision, siblings: unverified).files(for: item)
      }
    }
  }
}

private let manifest = """
  {"format_version":1, "architecture":{"model_type":"muse_glimmer","text_model_type":"muse_glimmer_text"},
   "total_bytes":7, "shards":[{"filename":"model-1.rax","shard_index":0,"file_size":7}],
   "companion_files":{"draft/config.json":"draft/config.json","draft/model.safetensors":"draft/model.safetensors"}}
  """

@Test func raxRejectsUnsafeAndInconsistentManifests() throws {
  func parse(_ json: String) throws -> RAXManifest {
    try JSONDecoder().decode(RAXManifest.self, from: Data(json.utf8))
  }
  let type = "muse_glimmer_text"
  #expect(throws: Problem.self) { _ = try LocalModel.supportedType(["model_type": type]) }
  let valid = try parse(manifest)
  #expect(try valid.files(for: type).isSuperset(of: RAXManifest.draft))
  #expect(throws: Problem.self) { _ = try valid.files(for: "qwen4_moe_text") }
  #expect(throws: Problem.self) { try valid.checkSizes(["model-1.rax": 6]) }
  for (key, replacement) in [
    ("model-1.rax", "../model.rax"), ("model-1.rax", "draft/other.rax"),
    ("model-1.rax", "model.safetensors"), ("draft/config.json", "draft/../../config.json"),
    ("draft/config.json", "config.json"), ("draft/model.safetensors", "unknown.safetensors"),
    (#""format_version":1"#, #""format_version":2"#), (#""total_bytes":7"#, #""total_bytes":8"#),
    (#""shard_index":0"#, #""shard_index":1"#),
  ] {
    let invalid = try parse(manifest.replacingOccurrences(of: key, with: replacement))
    #expect(throws: Problem.self) { _ = try invalid.files(for: type) }
  }
}

/// A small Hub snapshot exercises the real downloader without fetching model weights.
private final class FixtureHub: URLProtocol, @unchecked Sendable {
  static let revision = String(repeating: "a", count: 40)
  static let contents = [
    "config.json":
      #"{"text_config":{"model_type":"muse_glimmer_text","max_position_embeddings":8192}}"#,
    "tokenizer.json": "{}", "model-1.rax": "weights", "draft/model.safetensors": "draft",
    "draft/config.json": #"{"dflash_config":{}}"#, RAXManifest.filename: manifest,
  ]

  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    guard let url = request.url else { return }
    do {
      let data: Data
      if url.path.hasPrefix("/api/models/") {
        let files: [[String: Any]] = Self.contents.map { name, value in
          let digest = SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }
            .joined()
          return ["rfilename": name, "size": value.utf8.count, "lfs": ["sha256": digest]]
        }
        data = try JSONSerialization.data(withJSONObject: ["sha": Self.revision, "siblings": files])
      } else {
        let name = url.path.components(separatedBy: "/resolve/\(Self.revision)/").last ?? ""
        guard let contents = Self.contents[name] else { throw URLError(.badURL) }
        let corrupt = url.path.contains("/corrupt/") && name == "model-1.rax"
        data = Data((corrupt ? "invalid" : contents).utf8)
      }
      let response = HTTPURLResponse(
        url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
      client?.urlProtocol(self, didLoad: data)
      client?.urlProtocolDidFinishLoading(self)
    } catch { client?.urlProtocol(self, didFailWithError: error) }
  }
}

@Test func raxDownloadVerifiesAndInstallsCompanions() async throws {
  let root = URL.temporaryDirectory.appending(path: UUID().uuidString)
  let fm = FileManager.default
  defer { try? fm.removeItem(at: root) }
  func install(_ name: String) async throws -> URL {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [FixtureHub.self]
    let item = CatalogModel.remote(
      owner: "test", name: name, revision: FixtureHub.revision, files: Set(FixtureHub.contents.keys)
    )
    return try await Downloader.install(item, in: root, configuration: config) { _ in }
  }
  await #expect(throws: Problem.self) { _ = try await install("corrupt") }
  #expect(try fm.contentsOfDirectory(atPath: root.path).isEmpty)
  let folder = try await install("valid")
  let model = try LocalModel(folder: folder)
  #expect(model.bytes == FixtureHub.contents.values.reduce(0) { $0 + Int64($1.utf8.count) })
  #expect(model.hasBundledDraft && model.supportsDFlash)
  #expect(model.limit == 8192)
  var config = Configuration()
  #expect(config.arguments(model).contains("--no-draft"))
  #expect(config.arguments(model).contains("--no-disk-cache"))
  config.useDFlash = true
  #expect(!config.arguments(model).contains("--no-draft"))
  #expect(!config.arguments(model).contains(CatalogModel.draft.folder.path))
  await #expect(throws: Problem.self) { _ = try await install("valid") }
  let draft = folder.appending(path: "draft")
  let moved = root.appending(path: "other")
  try fm.moveItem(at: draft, to: moved)
  try fm.createSymbolicLink(at: draft, withDestinationURL: moved)
  #expect(throws: (any Error).self) { _ = try LocalModel(folder: folder) }
  try fm.removeItem(at: draft)
  try fm.moveItem(at: moved, to: draft)
  try Data([1]).write(to: folder.appending(path: "model-1.rax"))
  #expect(throws: Problem.self) { _ = try LocalModel(folder: folder) }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["INFERRAX_TEST_HUB"] == "1"))
func inferraxHubMetadata() async throws {
  let hub = HubClient()
  for model in CatalogModel.inferrax {
    let inspected = try await ModelLookup.inspect(model.url.absoluteString, preferCatalog: false)
    #expect(inspected.folder == model.folder)
    #expect(inspected.files == model.files)
    #expect(inspected.revision == model.revision)
    let data = try await hub.metadata(model.revisionURL)
    let files = try JSONDecoder().decode(Snapshot.self, from: data).files(for: model)
    let bytes = files.reduce(Int64(0)) { $0 + $1.size }
    #expect(String(format: "%.2f GB", Double(bytes) / 1e9) == model.downloadSize)
    if model.id == "Muse-Glimmer-1.5-30B-rax" {
      // Exercise the installer's file transfer with just the small draft configuration.
      let file = try #require(files.first { $0.rfilename == "draft/config.json" })
      let source = model.url.appending(path: "resolve/\(model.revision)/\(file.rfilename)")
      let temp = try await hub.download(source) { _ in }
      defer { try? FileManager.default.removeItem(at: temp) }
      let config = try Data(contentsOf: temp)
      #expect(config.count == file.size)
      let json = try JSONSerialization.jsonObject(with: config) as? [String: Any]
      #expect(json?["dflash_config"] != nil)
    }
  }
}
