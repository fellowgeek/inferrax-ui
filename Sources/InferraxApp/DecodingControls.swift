import SwiftUI

struct DecodingControls: View {
  @Binding var options: DecodingOptions
  @Binding var seed: String
  let invalidSeed: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Decoding").font(.headline)
        Spacer()
        Picker("Decoding", selection: $options.sampling) {
          Text("Greedy").tag(false)
          Text("Sampling").tag(true)
        }.pickerStyle(.segmented).labelsHidden().fixedSize()
      }
      if options.sampling {
        Text("Sample from likely tokens for more variety. This can be slower than greedy decoding.")
          .foregroundStyle(Color.detail)
        VStack(spacing: 8) {
          parameter(
            "Temperature", value: $options.temperature, range: 0.05...2,
            step: 0.05, hint: "Higher values give less likely tokens a greater chance.")
          parameter(
            "Top P", value: $options.topP, range: 0.05...1,
            step: 0.05,
            hint: "Keep the smallest set of candidates with this combined probability. 1 keeps all."
          )
          parameter(
            "Top K",
            value: Binding(
              get: { Double(options.topK) }, set: { options.topK = Int($0.rounded()) }
            ), range: 0...256, step: 1,
            hint:
              "Keep this many of the most likely tokens before applying Top P. 0 removes this limit."
          )
        }
        HStack {
          Text("Seed").fontWeight(.medium)
          Spacer()
          TextField("Random", text: $seed)
            .accessibilityLabel("Seed").multilineTextAlignment(.trailing).monospacedDigit()
            .frame(width: 185).textFieldStyle(.roundedBorder)
          IconButton(title: "Generate a fixed seed", symbol: "dice") {
            seed = String(UInt32.random(in: .min ... .max))
          }
          IconButton(title: "Use a random seed for each reply", symbol: "xmark.circle") {
            seed = ""
          }.disabled(seed.isEmpty)
        }
        if invalidSeed {
          Text("Enter a whole number in the signed 64-bit range or leave the seed blank.")
            .foregroundStyle(.red)
        } else {
          Text(
            "Leave blank for a new seed each time. Use a fixed seed to repeat a reply with the same model, conversation and settings."
          )
          .foregroundStyle(Color.detail)
        }
        Button("Reset sampling settings") {
          options = DecodingOptions(sampling: true)
          seed = ""
        }
      } else {
        Text(
          "Selects the most likely token at each step. Use Sampling to adjust temperature, top P, top K and seed."
        )
        .foregroundStyle(Color.detail)
      }
    }.fixedSize(horizontal: false, vertical: true)
  }

  private func parameter(
    _ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double, hint: String
  ) -> some View {
    HStack(spacing: 10) {
      Text(title).frame(width: 90, alignment: .leading)
      Slider(
        value: Binding(
          get: { value.wrappedValue },
          set: { value.wrappedValue = ($0 / step).rounded() * step }
        ), in: range
      ).accessibilityLabel(title)
        .accessibilityAdjustableAction { direction in
          let delta = direction == .increment ? step : -step
          value.wrappedValue = min(
            range.upperBound, max(range.lowerBound, value.wrappedValue + delta))
        }
      Text(value.wrappedValue, format: .number.precision(.fractionLength(step == 1 ? 0 : 2)))
        .monospacedDigit().frame(width: 42, alignment: .trailing)
    }.help(hint)
  }
}
