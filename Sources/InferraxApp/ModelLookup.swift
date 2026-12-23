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

  static func inspect(_ input: String) async throws -> CatalogModel {
    let (owner, name) = try repository(input)
    let id = "\(owner)/\(name)"
    let data = try await metadata("https://huggingface.co/api/models/\(id)?blobs=true")
    let snapshot = try JSONDecoder().decode(Snapshot.self, from: data)
    guard snapshot.sha.wholeMatch(of: /[a-f0-9]{40}/) != nil else {
      throw Problem("Cannot identify the model revision.")
    }
    let base = "https://huggingface.co/\(id)/resolve/\(snapshot.sha)/"
    let available = Set(snapshot.siblings.map(\.rfilename))
    guard available.isSuperset(of: ["config.json", "tokenizer.json"]) else {
      throw Problem("Missing model configuration or tokenizer. Choose an MLX SafeTensors model.")
    }
    let configData = try await metadata(base + "config.json")
    let config = try JSONSerialization.jsonObject(with: configData) as? [String: Any]
    let text = config?["text_config"] as? [String: Any] ?? config
    _ = try LocalModel.supportedType(text)
    guard config?["quantization"] is [String: Any] || text?["quantization"] is [String: Any] else {
      throw Problem(
        "Choose an MLX quantized checkpoint. Look for a 4-bit model from mlx-community.")
    }
    var names: Set<String> = ["config.json", "tokenizer.json"]
    names.formUnion(
      available.intersection([
        "tokenizer_config.json", "generation_config.json", "chat_template.jinja",
      ]))
    let index = "model.safetensors.index.json"
    if available.contains(index) {
      let data = try await metadata(base + index)
      names.insert(index)
      names.formUnion(try weights(data))
    } else {
      names.insert("model.safetensors")
    }
    var item = CatalogModel(
      size: "", revision: snapshot.sha, downloadSize: "",
      repository: .init(owner: owner, name: name, files: names))
    let files = try snapshot.files(for: item)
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

  private static func metadata(_ address: String) async throws -> Data {
    let request = URLRequest(url: URL(string: address)!, timeoutInterval: 20)
    let (url, response) = try await URLSession.shared.download(for: request)
    defer { try? FileManager.default.removeItem(at: url) }
    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
      throw Problem(
        "Couldn’t read this public model. Check the link or use Add folder for a private model.")
    }
    guard let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 16_777_216
    else {
      throw Problem("The model metadata is too large to inspect.")
    }
    return try Data(contentsOf: url)
  }
}
