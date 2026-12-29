import Foundation

extension CatalogModel {
  static let communityURL = URL(string: "https://huggingface.co/Inferrax")!

  private static func rax(
    _ name: String, _ title: String, _ hint: String, _ revision: String, _ size: String,
    shards: Int, companions: Set<String>
  ) -> Self {
    let weights = (1...shards).map { String(format: "model-%05d-of-%05d.rax", $0, shards) }
    let files: Set<String> = [
      RAXManifest.filename, "config.json", "tokenizer.json", "tokenizer_config.json",
      "chat_template.jinja",
    ]
    return Self(
      id: name, title: title, hint: hint, revision: revision, downloadSize: size,
      organization: "Inferrax", repositoryName: name,
      files: files.union(weights).union(companions))
  }

  static let inferrax: [Self] = [
    rax(
      "Muse-Glimmer-1.5-30B-rax", "Muse Glimmer 1.5 30B", "Includes DFlash2",
      "7c21e565e75bf89a55f4e9914ce38ff106386526", "22.98 GB", shards: 5,
      companions: RAXManifest.draft.union(["generation_config.json"])),
    rax(
      "Inkling-2-Mini-rax", "Inkling 2 Mini", "Includes DFlash2 and MTP",
      "5286a3fe87be30f5d6141713fa457c96f7145086", "18.94 GB", shards: 5,
      companions: RAXManifest.draft.union(["generation_config.json", "mtp.safetensors"])),
    rax(
      "Qwen4-35B-A3B-rax", "Qwen4 35B A3B", "Includes DFlash2",
      "0d97447bdae6619c5b871cacc49c0c1f428551d6", "32.95 GB", shards: 8,
      companions: RAXManifest.draft.union(["generation_config.json", "preprocessor_config.json"])),
    rax(
      "Mistral-Large-5-95B-A7B-mxfp4-rax", "Mistral Large 5 95B A7B", "MXFP4",
      "02fd4e1d979138c90b190a43ce34679796cc58a8", "48.25 GB", shards: 12,
      companions: ["preprocessor_config.json"]),
    rax(
      "DeepSeek-V4.1-Flash-1.4bit-rax", "DeepSeek V4.1 Flash", "1.4-bit with Engram tables",
      "61d7f10a624adeb8af93b23dd1557a9b04e52fd2", "304.65 GB", shards: 26,
      companions: RAXManifest.engram.union(["generation_config.json", "jang_config.json"])),
  ]
}

/// The parts of a sharded Inferrax checkpoint needed before the engine maps its weights.
struct RAXManifest: Decodable {
  static let filename = "manifest.rax.json"
  static let draft: Set<String> = ["draft/config.json", "draft/model.safetensors"]
  // This release stores its FP8 tables outside the manifest's shard list.
  static let engram: Set<String> = [
    "engram/engram_aux.safetensors", "engram/model-00047-of-00048.safetensors",
    "engram/model-00048-of-00048.safetensors",
  ]
  private static let companions = Set([
    "config.json", "tokenizer.json", "tokenizer_config.json", "chat_template.jinja",
    "generation_config.json", "preprocessor_config.json", "jang_config.json", "mtp.safetensors",
  ]).union(draft)

  struct Shard: Decodable {
    let filename: String
    let shard_index: Int
    let file_size: Int64
  }

  struct Architecture: Decodable {
    let model_type: String
    let text_model_type: String?
  }

  let format_version: Int
  let architecture: Architecture
  let total_bytes: Int64
  let shards: [Shard]
  let companion_files: [String: String]?

  /// Use the same file selection for a Hub preview and a local folder.
  func files(for type: String) throws -> Set<String> {
    guard format_version == 1, (architecture.text_model_type ?? architecture.model_type) == type,
      (1...1024).contains(shards.count)
    else { throw Problem("Unsupported RAX version, architecture or shard count.") }

    var names: Set<String> = [Self.filename, "config.json", "tokenizer.json"]
    var total: Int64 = 0
    for (index, shard) in shards.enumerated() {
      guard shard.shard_index == index, (1..<64_000_000_000).contains(shard.file_size),
        shard.filename.wholeMatch(of: /[A-Za-z0-9_][A-Za-z0-9_.-]{0,220}\.rax/) != nil,
        names.insert(shard.filename).inserted
      else { throw Problem("This RAX checkpoint has an invalid shard list.") }
      total += shard.file_size
    }
    guard total == total_bytes else {
      throw Problem("The RAX shard sizes don’t match the manifest.")
    }
    for (name, path) in companion_files ?? [:] {
      guard name == path, Self.companions.contains(path) else {
        throw Problem("This RAX checkpoint requires unsupported companion files.")
      }
      names.insert(path)
    }
    guard names.isDisjoint(with: Self.draft) || names.isSuperset(of: Self.draft) else {
      throw Problem("The RAX checkpoint has an incomplete draft model.")
    }
    if type == "deepseek_v41_text" || type == "deepseek_v41" {
      names.formUnion(Self.engram)
    }
    return names
  }

  func checkSizes(_ sizes: [String: Int64]) throws {
    for shard in shards where sizes[shard.filename] != shard.file_size {
      throw Problem("Missing or incomplete RAX shard. Check \(shard.filename).")
    }
  }
}
