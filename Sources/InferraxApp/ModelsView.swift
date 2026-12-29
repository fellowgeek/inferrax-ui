import SwiftUI

struct ModelsView: View {
  @Bindable var space: Workspace

  @State private var showImport = false
  @State private var pendingDownload: CatalogModel?

  var body: some View {
    ScrollViewReader { reader in
      library
        .sheet(isPresented: $showImport) {
          ImportModelView(space: space) { reader.scrollTo("inferrax", anchor: .top) }
        }
        .alert(
          "Download \(pendingDownload?.title ?? "model")?",
          isPresented: Binding(
            get: { pendingDownload != nil },
            set: { if !$0 { pendingDownload = nil } }),
          presenting: pendingDownload
        ) { item in
          Button("Cancel", role: .cancel) {}
          Button("Download \(item.downloadSize)") { space.install(item) }
        } message: { item in
          Text("This model will use \(item.downloadSize) of storage on this Mac.")
        }
    }
  }

  private var library: some View {
    PanelLayout(detailFraction: 0.34) {
      HStack {
        Text("Model library").font(.title2.bold())
        Spacer()
        Button {
          space.addFolder()
        } label: {
          Label("Add folder…", systemImage: "folder.badge.plus")
        }
        .controlSize(.large).disabled(space.busy)
        Button("From Hugging Face…") { showImport = true }
          .controlSize(.large).buttonStyle(.borderedProminent).disabled(space.download != nil)
      }
    } primary: {
      if let remote = space.remoteModel {
        modelRow(remote)
        Divider()
      }
      Text("On this Mac").font(.headline)
      if space.models.isEmpty {
        Text("Download a model below or add a local RAX or MLX folder.").foregroundStyle(
          Color.detail)
      }
      ForEach(space.models) { model in
        HStack(spacing: 12) {
          Image(systemName: "cube").font(.title2).foregroundStyle(.tint)
          VStack(alignment: .leading, spacing: 4) {
            Text(model.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            Text(ByteCountFormatter.string(fromByteCount: model.bytes, countStyle: .file))
              .foregroundStyle(Color.detail)
          }.help(model.id)
          Spacer()
          IconButton(title: "Show in Finder", symbol: "folder") {
            NSWorkspace.shared.activateFileViewerSelecting([model.folder])
          }
          Button {
            space.choose(model)
          } label: {
            if model == space.selected {
              Label("Selected", systemImage: "checkmark")
            } else {
              Text("Use model")
            }
          }.disabled(space.busy)
        }
      }
      if space.engine.ready {
        Text("Switching models disconnects the current server.").foregroundStyle(Color.detail)
      }
      Divider().padding(.vertical, 4)
      HStack {
        Text("Inferrax RAX models").font(.headline)
        Spacer()
        Link("View on Hugging Face ↗", destination: CatalogModel.communityURL)
      }.id("inferrax")
      ForEach(CatalogModel.inferrax) { item in modelRow(item) }
      Divider().padding(.vertical, 4)
      Text("Built-in models").font(.headline)
      ForEach(CatalogModel.builtIn) { item in modelRow(item) }
    } detail: {
      Label("Adding more models", systemImage: "book").font(.headline)
      guide(
        "Download from Hugging Face",
        "Click a model name to review its license, or paste a public link in From Hugging Face. Check the size before downloading, then select Open chat."
      )
      guide(
        "Use an existing model",
        "Choose Add folder and select the folder containing the configuration, tokenizer and all weight files. Keep RAX manifests and companion folders in place."
      )
      guide(
        "Supported formats",
        "Choose sharded RAX models from Inferrax or quantized MLX versions of Qwen3.5, Qwen3-Next, Qwen4 MoE or Mistral Large 5. GGUF support is limited to the built-in Gemma 3 model."
      )
    }
  }

  private func guide(_ title: String, _ text: String) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      Text(title).fontWeight(.medium)
      Text(text).foregroundStyle(Color.detail).lineSpacing(2)
    }.fixedSize(horizontal: false, vertical: true)
  }

  func modelRow(_ item: CatalogModel) -> some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        Link(destination: item.url) {
          HStack(spacing: 4) {
            Text(item.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            Image(systemName: "arrow.up.right").font(.caption)
          }
        }
        Text("\(item.hint)  ·  \(item.downloadSize)").foregroundStyle(Color.detail).lineLimit(2)
      }
      Spacer()
      if let installed = space.models.first(where: { $0.name == item.id }) {
        Button("Open chat") { space.choose(installed) }.disabled(space.busy)
      } else if space.downloading == item.id {
        Text(space.progress >= 1 ? "Verifying…" : space.progress.percentage)
          .monospacedDigit()
        ProgressView(value: space.progress).accessibilityValue(space.progress.percentage).frame(
          width: 96)
        IconButton(title: "Cancel download", symbol: "xmark.circle") {
          space.download?.cancel()
        }
      } else {
        Button {
          if item.files.contains(RAXManifest.filename) || item.id == CatalogModel.qwen4.id {
            pendingDownload = item
          } else {
            space.install(item)
          }
        } label: {
          Label("Download", systemImage: "arrow.down.circle")
        }
        .accessibilityLabel("Download \(item.title), \(item.downloadSize)")
        .disabled(space.download != nil)
      }
    }.padding(.vertical, 4)
  }
}

private struct ImportModelView: View {
  let space: Workspace
  let showCommunity: () -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var input = ""
  @State private var result: CatalogModel?
  @State private var error: String?
  @State private var lookup: Task<Void, Never>?

  private var isCommunity: Bool {
    let link = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let community = CatalogModel.communityURL.absoluteString.lowercased()
    return link == community || link == community + "/"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Add from Hugging Face").font(.title2.bold())
      VStack(alignment: .leading, spacing: 8) {
        Text(
          "Paste a public model link or repository ID for a sharded Inferrax RAX or quantized MLX model."
        )
        Link("Browse Inferrax models ↗", destination: CatalogModel.communityURL)
        Link(
          "Browse Qwen3.5 models from mlx-community ↗",
          destination: URL(string: "https://huggingface.co/mlx-community/models?search=Qwen3.5")!)
      }
      TextField("mlx-community/Qwen3.5-9B-4bit", text: $input)
        .textFieldStyle(.roundedBorder).controlSize(.large)
        .accessibilityLabel("Hugging Face URL or repository ID")
        .disabled(lookup != nil)
        .onChange(of: input) {
          result = nil
          error = nil
        }
      if isCommunity {
        Text("The model library lists Inferrax models with download sizes and license links.")
          .foregroundStyle(Color.detail)
      } else if let result {
        VStack(alignment: .leading, spacing: 6) {
          if space.models.contains(where: { $0.name == result.id }) {
            Label(result.title, systemImage: "checkmark.circle").fontWeight(.medium)
            Text("Already on this Mac · \(result.downloadSize)").foregroundStyle(Color.detail)
          } else {
            Label(result.downloadSize + " download", systemImage: "arrow.down.circle")
              .fontWeight(.medium)
            Text(
              "Memory needs depend on your context window. Review the source and license before downloading."
            )
            .foregroundStyle(Color.detail)
          }
          Link("Review model and license ↗", destination: result.url)
        }
      } else if let error {
        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(Color.detail)
      } else {
        Text("Check the model’s format and size first. The download starts when you approve it.")
          .foregroundStyle(Color.detail)
      }
      HStack {
        if lookup != nil {
          ProgressView().controlSize(.small)
          Text("Checking model…").foregroundStyle(Color.detail)
        }
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        if isCommunity {
          Button("Show Inferrax models") {
            dismiss()
            showCommunity()
          }.keyboardShortcut(.defaultAction)
        } else if let item = result {
          if let installed = space.models.first(where: { $0.name == item.id }) {
            Button("Open chat") {
              dismiss()
              space.choose(installed)
            }.keyboardShortcut(.defaultAction).disabled(space.busy)
          } else {
            Button("Download " + item.downloadSize) {
              space.remoteModel = CatalogModel.all.contains { $0.id == item.id } ? nil : item
              space.install(item)
              dismiss()
            }.keyboardShortcut(.defaultAction).disabled(space.download != nil)
          }
        } else {
          Button("Check model") {
            error = nil
            lookup = Task {
              defer { lookup = nil }
              do { result = try await ModelLookup.inspect(input) } catch {
                if !Task.isCancelled {
                  self.error =
                    (error as? Problem)?.errorDescription
                    ?? "Couldn’t read the model details. Check your connection and the model link."
                }
              }
            }
          }.keyboardShortcut(.defaultAction).disabled(
            lookup != nil || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }.controlSize(.large)
    }.padding(24).frame(width: 465).fixedSize(horizontal: false, vertical: true)
      .onDisappear { lookup?.cancel() }
  }
}
