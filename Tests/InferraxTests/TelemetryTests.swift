import Foundation
import Testing

@testable import InferraxApp

@Test func telemetryShowsActiveRequestsAndNewestResultsFirst() throws {
  let data = Data(
    """
    {
      "model":"test", "max_model_len":4096, "version":"0.2.0", "metal":"METAL 4.1",
      "created":1234, "quant":"native", "act_quant":"auto", "kv":"fp16",
      "spec_format":"mtp (depth=3)", "concurrency":1, "expert_budget_bytes":100,
      "tps_history":[0,100,0,200], "mem_gib_history":[1.1,2,3,4], "peak_tps":201,
      "sample":{
        "active_requests":1, "total_requests":3, "total_tokens_generated":103,
        "prefix_capacity":1, "prefix_entries":1, "prefix_cached_tokens":12,
        "draft_verified":6, "draft_accepted":3, "expert_resident_bytes":30,
        "expert_hits":10, "expert_misses":1, "shared_cache_bytes":10,
        "phys_footprint_bytes":4294967296, "phys_footprint_peak_bytes":4294967296,
        "in_flight":[
          {"path":"/v1/messages","stream":true,"prompt_tokens":44,"cached_tokens":12,
           "output_tokens":3,"elapsed_ms":100,"live_tok_s":200,"ttft_ms":90}
        ],
        "recent":[
          {"path":"/v1/completions","stream":false,"prompt_tokens":22,"cached_tokens":0,
           "output_tokens":0,"elapsed_ms":0,"clock":"01:23:40","status":400,"ttft_ms":null},
          {"path":"/v1/chat/completions","stream":true,"prompt_tokens":30,"cached_tokens":0,
           "output_tokens":100,"elapsed_ms":1200,"clock":"01:23:45","status":200,
           "ttft_ms":210,"tok_s":100}
        ]
      }
    }
    """.utf8)
  let address = "http://127.0.0.1:49172"
  let source = TelemetrySource(address: address, model: "test", context: 4096)
  let hud = try source.decode(data)
  #expect(hud.averageTps == 150)
  #expect(hud.speculation == "MTP")
  #expect(hud.sample.physFootprintBytes == 4_294_967_296)
  #expect(hud.sample.requests.map(\.status) == [nil, 200, 400])
  #expect(hud.sample.requests.first?.liveTokS == 200)
  #expect(hud.sample.firstTokenTimes == [210])
  #expect(throws: URLError.self) {
    _ = try TelemetrySource(address: address, model: "other", context: 4096).decode(data)
  }
  #expect(throws: URLError.self) {
    _ = try TelemetrySource(address: address, model: "test", context: 8192).decode(data)
  }
}

@Test @MainActor func apiStartupIsOptInAndNeverSubstitutesAnotherModel() throws {
  let suite = UUID().uuidString
  let defaults = try #require(UserDefaults(suiteName: suite))
  let folder = FileManager.default.temporaryDirectory.appending(path: suite)
  let file = folder.appending(path: "history.json")
  defer {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: folder)
  }
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
  try Data(#"{"model_type":"qwen3_5_text"}"#.utf8).write(to: folder.appending(path: "config.json"))
  for name in ["tokenizer.json", "model.safetensors"] {
    try Data("fixture".utf8).write(to: folder.appending(path: name))
  }
  defaults.set([folder.path], forKey: "imports")
  let space = Workspace(historyURL: file, defaults: defaults)
  space.selected = try LocalModel(folder: folder)
  space.startServerIfConfigured()
  #expect(!space.busy && space.error == nil)
  var config = space.config
  config.startServerOnLaunch = true
  space.apply(config)
  #expect(!space.busy)
  #expect(defaults.string(forKey: "model") == folder.path)
  defaults.set("/missing", forKey: "model")
  let relaunched = Workspace(historyURL: file, defaults: defaults)
  #expect(relaunched.config.startServerOnLaunch == true)
  #expect(relaunched.selected != nil)
  relaunched.startServerIfConfigured()
  #expect(relaunched.error != nil)
  #expect(!relaunched.busy && relaunched.engine.phase == .idle)
  #expect(relaunched.panel == .chat)
  relaunched.choose(try #require(relaunched.selected))
  #expect(defaults.string(forKey: "model") == relaunched.selected?.id)
  config.startServerOnLaunch = nil
  relaunched.apply(config)
  let disabled = Workspace(historyURL: file, defaults: defaults)
  disabled.startServerIfConfigured()
  #expect(!disabled.busy && disabled.error == nil)
}
