import SwiftUI

struct TelemetryView: View {
  let space: Workspace

  var body: some View {
    Group {
      if space.selected?.usesGemma == true {
        notice(
          "Telemetry requires Inferrax",
          "Gemma uses llama.cpp. Choose an Inferrax model to see live metrics."
        ) {
          Button("Model library") { space.panel = .models }
        }
      } else if space.engine.phase == .starting {
        notice("Starting the local API", space.selected?.title ?? "Loading model…") {
          Button("Cancel startup") { space.task?.cancel() }
        }
      } else if !space.engine.ready {
        notice(
          "Engine telemetry",
          space.selected.map { "Start \($0.title) to see live metrics." }
            ?? "Choose an Inferrax model to see throughput, memory and request timings."
        ) {
          Button(space.selected == nil ? "Choose model" : "Start server") { space.start() }
            .disabled(space.busy)
        }
      } else if let source = space.engine.telemetrySource {
        LiveTelemetry(source: source, visible: space.windowVisible).id(source)
      } else {
        notice(
          "This server doesn’t provide live telemetry",
          "Choose a free port in Local API to start the bundled Inferrax server."
        ) {
          Button("Local API") { space.panel = .api }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(red: 0.025, green: 0.043, blue: 0.079))
    .environment(\.colorScheme, .dark)
  }

  private func notice<Action: View>(
    _ title: String, _ detail: String, @ViewBuilder action: () -> Action
  ) -> some View {
    VStack(spacing: 12) {
      Image(systemName: "waveform.path.ecg").font(.largeTitle).foregroundStyle(HUD.cyan)
      Text(title).font(.title2.bold())
      Text(detail).foregroundStyle(HUD.muted).frame(maxWidth: 400)
      action().buttonStyle(.borderedProminent).controlSize(.large).tint(.ocean).padding(.top, 6)
    }
    .multilineTextAlignment(.center).padding(28)
  }
}

private struct LiveTelemetry: View {
  let source: TelemetrySource
  let visible: Bool
  @State private var snapshot: Telemetry?
  @State private var retrying = false

  var body: some View {
    Group {
      if let snapshot {
        Dashboard(data: snapshot, address: source.address)
      } else {
        Label(
          retrying ? "Telemetry unavailable. Reconnecting…" : "Connecting to telemetry…",
          systemImage: "waveform.path.ecg"
        ).foregroundStyle(HUD.cyan)
      }
    }
    .task(id: visible) {
      guard visible else { return }
      while !Task.isCancelled {
        do {
          let next = try await source.snapshot()
          guard !Task.isCancelled else { return }
          snapshot = next
          retrying = false
        } catch {
          guard !Task.isCancelled else { return }
          snapshot = nil
          retrying = true
        }
        try? await Task.sleep(for: retrying ? .seconds(2) : .milliseconds(250))
      }
    }
  }
}

private enum HUD {
  static let cyan = Color(red: 0.10, green: 0.91, blue: 0.97)
  static let green = Color(red: 0.08, green: 0.91, blue: 0.68)
  static let pink = Color(red: 1, green: 0.31, blue: 0.59)
  static let purple = Color(red: 0.76, green: 0.57, blue: 1)
  static let amber = Color(red: 1, green: 0.74, blue: 0.20)
  static let muted = Color(red: 0.61, green: 0.69, blue: 0.80)
  static let rule = Color(red: 0.15, green: 0.23, blue: 0.34)
  static let panel = Color(red: 0.052, green: 0.077, blue: 0.134)

  static func decimal(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(1)))
  }

  static func gib(_ bytes: Int) -> String { decimal(Double(bytes) / 1_073_741_824) }

  static func milliseconds(_ value: Double?) -> String {
    value.map { "\($0.formatted(.number.precision(.fractionLength(0)))) ms" } ?? "—"
  }
}

extension View {
  fileprivate func hudPanel(border: Color = HUD.rule) -> some View {
    padding(.horizontal, 14).padding(.vertical, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(HUD.panel, in: RoundedRectangle(cornerRadius: 10))
      .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(border) }
  }
}

private struct Dashboard: View {
  let data: Telemetry
  let address: String
  private var sample: Telemetry.Sample { data.sample }
  private var speed: Double { data.tpsHistory.last ?? 0 }
  private var uptime: String {
    let elapsed = max(0, Int(Date.now.timeIntervalSince1970) - max(0, data.created))
    return String(format: "%02d:%02d:%02d", elapsed / 3600, elapsed / 60 % 60, elapsed % 60)
  }

  var body: some View {
    GeometryReader { frame in
      let compact = frame.size.width < 760
      ScrollView {
        VStack(spacing: 12) {
          header(compact: compact)
          HStack(spacing: 12) {
            throughput(compact: compact)
            memory(compact: compact)
          }
          subsystems(compact: compact)
          RequestTable(sample: sample, compact: compact)
        }
        .font(.system(size: 12, design: .monospaced))
        .foregroundStyle(Color(white: 0.95))
        .padding(.horizontal, compact ? 16 : 24).padding(.vertical, 16)
      }
    }
  }

  private func header(compact: Bool) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Text("INFERRAX").font(.system(size: 15, weight: .bold, design: .monospaced))
          .foregroundStyle(HUD.cyan)
        Text("v\(data.version)").foregroundStyle(HUD.pink)
        Text(data.metal).foregroundStyle(HUD.panel)
          .padding(.horizontal, 7).padding(.vertical, 3)
          .background(HUD.cyan, in: RoundedRectangle(cornerRadius: 4))
        Spacer(minLength: 4)
        Circle().fill(HUD.cyan).frame(width: 9, height: 9)
        Text("LIVE").foregroundStyle(HUD.cyan)
        if !compact { Text(address).textSelection(.enabled) }
        Text(
          speed > 0 ? "\(HUD.decimal(speed)) tok/s" : sample.activeRequests > 0 ? "PREFILL" : "IDLE"
        )
        .foregroundStyle(HUD.panel).padding(.horizontal, 9).padding(.vertical, 4)
        .background(speed > 0 ? HUD.pink : HUD.muted, in: RoundedRectangle(cornerRadius: 4))
        Text(uptime).foregroundStyle(HUD.cyan).help("Server uptime")
      }.fontWeight(.semibold)
      HStack(spacing: 14) {
        Text("MODEL \(data.model)").lineLimit(1).truncationMode(.middle).help(data.model)
        Spacer(minLength: 0)
        if !compact { formats }
        Text("CTX \(data.maxModelLen.formatted())")
        Text("SLOTS \(sample.activeRequests)/\(data.concurrency)")
      }.foregroundStyle(HUD.muted)
      if compact {
        HStack(spacing: 14) {
          Text(address).textSelection(.enabled)
          Spacer(minLength: 0)
          formats
        }.foregroundStyle(HUD.muted)
      }
    }.hudPanel(border: HUD.cyan.opacity(0.8))
  }

  @ViewBuilder private var formats: some View {
    Text("QUANT \(data.quant)/\(data.actQuant)")
    Text("SPEC \(data.speculation)").help(data.specFormat ?? "Speculative decoding is off")
    Text("KV \(data.kv)")
  }

  private func throughput(compact: Bool) -> some View {
    VStack(spacing: 9) {
      HStack {
        Text("THROUGHPUT").foregroundStyle(HUD.cyan).bold()
        Spacer()
        if !compact {
          Text("avg \(data.averageTps.map(HUD.decimal) ?? "—")")
            .help("Average tokens per second across active samples in the chart")
        }
        Text("peak \(HUD.decimal(data.peakTps))").foregroundStyle(HUD.pink)
      }
      Waveform(values: data.tpsHistory, color: HUD.cyan, tip: HUD.pink)
        .accessibilityLabel("Throughput in tokens per second")
      HStack {
        Text("\(sample.totalTokensGenerated.formatted()) tokens out")
        Spacer()
        Text(
          sample.totalRequests == 1 ? "1 request" : "\(sample.totalRequests.formatted()) requests")
      }.foregroundStyle(HUD.muted).lineLimit(1).minimumScaleFactor(0.9)
    }.hudPanel()
  }

  private func memory(compact: Bool) -> some View {
    VStack(spacing: 9) {
      HStack {
        Text(compact ? "MEMORY" : "UNIFIED MEMORY").foregroundStyle(HUD.green).bold()
        Spacer()
        Text("\(HUD.gib(sample.physFootprintBytes)) GiB").foregroundStyle(HUD.green)
        if !compact { Text("peak \(HUD.gib(sample.physFootprintPeakBytes))") }
      }
      Waveform(values: data.memGibHistory, color: HUD.green, tip: HUD.green)
        .accessibilityLabel("Engine memory in gibibytes")
      HStack {
        let times = sample.firstTokenTimes
        Text("TTFT \(HUD.milliseconds(times.last))")
          .foregroundStyle(HUD.purple)
          .help("Time to first token for the latest completed request with timing data")
        let maximum = max(times.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 3) {
          ForEach(times.suffix(compact ? 10 : 20).indices, id: \.self) { i in
            Rectangle().fill(i == times.count - 1 ? HUD.pink : HUD.cyan)
              .frame(width: 5, height: max(2, 13 * times[i] / maximum))
          }
        }.frame(height: 14, alignment: .bottom).accessibilityHidden(true)
        Spacer()
      }
    }.hudPanel()
  }

  private func subsystems(compact: Bool) -> some View {
    let lookups = Double(sample.expertHits) + Double(sample.expertMisses)
    let hitRate = lookups > 0 ? (Double(sample.expertHits) / lookups).percentage : "—"
    let ram = Int(ProcessInfo.processInfo.physicalMemory)
    let acceptance =
      sample.draftVerified > 0
      ? (Double(sample.draftAccepted) / Double(sample.draftVerified)).percentage
      : (data.specFormat == nil ? "Off" : "Standby")
    return VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("SUBSYSTEM TELEMETRY").bold().foregroundStyle(HUD.purple)
        Spacer()
        Text("\(HUD.gib(sample.sharedCacheBytes)) GiB shared cache").foregroundStyle(HUD.muted)
      }
      let columns = Array(repeating: GridItem(.flexible(), spacing: 24), count: compact ? 1 : 2)
      LazyVGrid(columns: columns, spacing: 9) {
        meter(
          "EXPERTS", HUD.amber, sample.expertResidentBytes, data.expertBudgetBytes,
          "\(HUD.gib(sample.expertResidentBytes))/\(HUD.gib(data.expertBudgetBytes)) GiB",
          "hit \(hitRate)"
        )
        .help("Expert cache memory and hit rate")
        meter(
          "PREFIX", HUD.green, sample.prefixEntries, sample.prefixCapacity,
          "\(sample.prefixEntries)/\(sample.prefixCapacity) slots",
          "\(sample.prefixCachedTokens.formatted()) saved"
        )
        .help("Occupied prefix cache slots and tokens reused")
        meter(
          "SPEC", HUD.purple, sample.draftAccepted, sample.draftVerified,
          acceptance, "\(sample.draftAccepted.formatted())/\(sample.draftVerified.formatted())"
        )
        .help("Speculative decoding acceptance rate and accepted versus verified tokens")
        meter(
          "UNIFIED", HUD.cyan, sample.physFootprintBytes, ram,
          "\(HUD.gib(sample.physFootprintBytes))/\(HUD.gib(ram)) GiB", ""
        )
        .help("Engine memory as a share of this Mac’s physical memory")
      }
    }.hudPanel()
  }

  private func meter(
    _ name: String, _ color: Color, _ used: Int, _ capacity: Int, _ value: String, _ detail: String
  ) -> some View {
    let fraction = capacity > 0 ? min(1, Double(used) / Double(capacity)) : 0
    return HStack(spacing: 8) {
      Text(name).foregroundStyle(color).frame(width: 55, alignment: .leading)
      HStack(spacing: 2) {
        ForEach(0..<12, id: \.self) { index in
          RoundedRectangle(cornerRadius: 2)
            .fill(Double(index) < fraction * 12 ? color : HUD.rule.opacity(0.7))
        }
      }.frame(minWidth: 54, maxWidth: 106, minHeight: 10, maxHeight: 10)
        .accessibilityHidden(true)
      Text(value).layoutPriority(1)
      if !detail.isEmpty { Text(detail).foregroundStyle(HUD.muted).layoutPriority(1) }
      Spacer(minLength: 0)
    }
    .lineLimit(1).minimumScaleFactor(0.9)
    .accessibilityElement(children: .combine)
  }
}

private struct Waveform: View {
  let values: [Double]
  let color: Color
  let tip: Color

  var body: some View {
    let peak = values.max() ?? 0
    let stepSize = peak >= 100 ? 20.0 : 2.0
    let high = max(stepSize, ceil(peak * 1.05 / stepSize) * stepSize)
    HStack(spacing: 9) {
      VStack(alignment: .trailing, spacing: 0) {
        Text(high.formatted())
        Spacer()
        Text((high / 2).formatted())
        Spacer()
        Text("0")
      }.font(.system(size: 11, design: .monospaced)).foregroundStyle(HUD.muted)
      Canvas { context, size in
        let top = 7.0
        let bottom = size.height - top
        let right = size.width - 4
        var grid = Path()
        for y in [top, size.height / 2, bottom] {
          grid.move(to: CGPoint(x: 0, y: y))
          grid.addLine(to: CGPoint(x: right, y: y))
        }
        context.stroke(grid, with: .color(HUD.rule), lineWidth: 1)
        guard let latest = values.last else { return }
        let step = right / CGFloat(max(values.count - 1, 1))
        func point(_ index: Int, _ value: Double) -> CGPoint {
          CGPoint(
            x: values.count == 1 ? right : CGFloat(index) * step,
            y: bottom - value / high * (bottom - top))
        }
        var line = Path()
        for (index, value) in values.enumerated() {
          if index == 0 {
            line.move(to: point(index, value))
          } else {
            line.addLine(to: point(index, value))
          }
        }
        if values.count > 1 {
          var area = line
          area.addLine(to: CGPoint(x: right, y: bottom))
          area.addLine(to: CGPoint(x: 0, y: bottom))
          area.closeSubpath()
          context.fill(area, with: .color(color.opacity(0.14)))
          context.stroke(
            line, with: .color(color), style: StrokeStyle(lineWidth: 1.8, lineJoin: .round))
        }
        let end = point(values.count - 1, latest)
        context.fill(
          Path(ellipseIn: CGRect(x: end.x - 3.5, y: end.y - 3.5, width: 7, height: 7)),
          with: .color(tip))
      }
    }
    .frame(height: 84)
    .accessibilityElement(children: .ignore)
    .accessibilityValue(values.last.map(HUD.decimal) ?? "—")
    .help("Latest \(values.count) samples, about four per second")
  }
}

private struct RequestTable: View {
  let sample: Telemetry.Sample
  let compact: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack {
        Text("LIVE NEURAL STREAM").bold().foregroundStyle(HUD.pink)
        Spacer()
        Text("\(sample.activeRequests) active · \(sample.totalRequests.formatted()) total")
          .foregroundStyle(HUD.muted)
      }
      if sample.requests.isEmpty {
        Text("Send a chat message or an API request to see it here.")
          .foregroundStyle(HUD.muted).padding(.vertical, 10)
      } else {
        Grid(alignment: .trailing, horizontalSpacing: compact ? 9 : 14, verticalSpacing: 8) {
          GridRow {
            Text("UTC").gridColumnAlignment(.leading)
            Text("HTTP")
            Text("ENDPOINT").frame(maxWidth: .infinity, alignment: .leading)
            Text("IN")
            Text("CACHED")
            Text("OUT")
            Text("TOK/S")
            Text("TTFT").help("Time to first token")
            if !compact { Text("ELAPSED") }
          }.foregroundStyle(HUD.muted)
          ForEach(Array(sample.requests.enumerated()), id: \.offset) { _, request in
            row(request)
          }
        }.font(.system(size: compact ? 11 : 12, design: .monospaced))
      }
    }.hudPanel()
  }

  private func row(_ request: Telemetry.Request) -> some View {
    let live = request.status == nil
    let rate = request.liveTokS ?? request.tokS
    return GridRow {
      if let clock = request.clock {
        Text(clock).foregroundStyle(HUD.muted)
      } else {
        Text(request.stream ? "STREAM" : "ACTIVE").bold().foregroundStyle(HUD.pink)
      }
      Text(request.status.map(String.init) ?? "—")
        .foregroundStyle((request.status ?? 200) >= 400 ? HUD.amber : HUD.green)
      HStack(spacing: 5) {
        Text(request.path).lineLimit(1).truncationMode(.middle).help(request.path)
        if !compact {
          if request.usedThinking == true {
            Image(systemName: "brain").accessibilityLabel("Thinking").help("Thinking")
          }
          if request.usedTools == true {
            Image(systemName: "wrench").accessibilityLabel("Tools").help("Tool use")
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      Text(request.promptTokens.formatted())
      Text(request.cachedTokens.formatted())
      Text(request.outputTokens.formatted())
      Text(rate.map(HUD.decimal) ?? "—")
      Text(HUD.milliseconds(request.ttftMs))
      if !compact { Text("\(HUD.decimal(request.elapsedMs / 1000)) s") }
    }
    .foregroundStyle(live ? HUD.cyan : Color(white: 0.9))
    .accessibilityElement(children: .combine)
  }
}
