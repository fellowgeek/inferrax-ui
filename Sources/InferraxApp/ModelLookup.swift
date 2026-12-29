import Foundation

enum ModelLookup {
  static func repository(_ input: String) throws -> (String, String) {
    var id = input.trimmingCharacters(in: .whitespacesAndNewlines)
    let prefix = "https://huggingface.co/"
    if id.hasPrefix(prefix) { id.removeFirst(prefix.count) }
    if id.hasSuffix("/") { id.removeLast() }
    let parts = id.split(separator: "/", omittingEmptySubsequences: false)
    guard parts.count == 2,
      parts.allSatisfy({
        $0.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]{0,95}/) != nil && !$0.contains("..")
          && !$0.contains("--") && !$0.hasSuffix(".")
      })
    else {
      throw Problem("Paste a Hugging Face model page or an ID like mlx-community/Qwen3.5-9B-4bit.")
    }
    return (String(parts[0]), String(parts[1]))
  }

  static func inspect(_ input: String, preferCatalog: Bool = true) async throws -> CatalogModel {
    let (owner, name) = try repository(input)
    // Pasted Inferrax links use the same pinned release as the library, even when offline.
    // The installer verifies the pinned snapshot before downloading any weights.
    if preferCatalog, let known = CatalogModel.known(owner: owner, name: name),
      known.files.contains(RAXManifest.filename)
    {
      return known
    }
    let id = "\(owner)/\(name)"
    let hub = HubClient()
    let data = try await hub.metadata(
      URL(string: "https://huggingface.co/api/models/\(id)?blobs=true")!)
    let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
    guard snapshot.sha.wholeMatch(of: /[a-f0-9]{40}/) != nil else {
      throw Problem("Cannot identify the model revision.")
    }
    let base = URL(string: "https://huggingface.co/\(id)/resolve/\(snapshot.sha)/")!
    let available = Set(snapshot.siblings.map(\.rfilename))
    guard available.isSuperset(of: ["config.json", "tokenizer.json"]) else {
      throw Problem("Missing model configuration or tokenizer. Choose a complete RAX or MLX model.")
    }
    let configData = try await hub.metadata(base.appending(path: "config.json"))
    let config = try JSONSerialization.jsonObject(with: configData) as? [String: Any]
    let text = config?["text_config"] as? [String: Any] ?? config
    let isRAX = available.contains(RAXManifest.filename)
    let type = try LocalModel.supportedType(text, rax: isRAX)
    var names: Set<String>
    let manifest: RAXManifest?
    if isRAX {
      let data = try await hub.metadata(base.appending(path: RAXManifest.filename))
      let rax = try JSONDecoder().decode(RAXManifest.self, from: data)
      names = try rax.files(for: type)
      manifest = rax
    } else {
      manifest = nil
      guard config?["quantization"] is [String: Any] || text?["quantization"] is [String: Any]
      else {
        throw Problem(
          "Choose an Inferrax RAX model or a quantized MLX checkpoint.")
      }
      names = ["config.json", "tokenizer.json"]
      names.formUnion(
        available.intersection([
          "tokenizer_config.json", "generation_config.json", "chat_template.jinja",
        ]))
      let index = "model.safetensors.index.json"
      if available.contains(index) {
        let data = try await hub.metadata(base.appending(path: index))
        names.insert(index)
        names.formUnion(try weights(data))
      } else {
        names.insert("model.safetensors")
      }
    }
    var item = CatalogModel.remote(owner: owner, name: name, revision: snapshot.sha, files: names)
    let files = try snapshot.files(for: item)
    try manifest?.checkSizes(
      Dictionary(uniqueKeysWithValues: files.map { ($0.rfilename, $0.size) }))
    let bytes = files.reduce(Int64(0)) { $0 + $1.size }
    item.downloadSize = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    return item
  }

  static func weights(_ data: Data) throws -> Set<String> {
    let names = Set(try JSONDecoder().decode(LocalModel.Index.self, from: data).weight_map.values)
    guard !names.isEmpty, names.count <= 1024,
      names.allSatisfy({
        $0.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]{0,220}\.safetensors/) != nil
      })
    else {
      throw Problem(
        "This model requires unsupported weight files. Choose a standard MLX checkpoint.")
    }
    return names
  }
}
