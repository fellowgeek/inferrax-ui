import SwiftUI

/// Keep the same views and focus when the window crosses the two-column threshold.
struct PanelLayout<Heading: View, Primary: View, Detail: View>: View {
  static var inset: CGFloat { 28 }
  var detailFraction: CGFloat = 0.5
  @ViewBuilder var heading: () -> Heading
  @ViewBuilder var primary: () -> Primary
  @ViewBuilder var detail: () -> Detail

  var body: some View {
    GeometryReader { geometry in
      let width = geometry.size.width - 2 * Self.inset
      let wide = width >= 940
      let columnWidth = width - 2 * Self.inset - 1
      let layout =
        wide
        ? AnyLayout(HStackLayout(alignment: .top, spacing: Self.inset))
        : AnyLayout(VStackLayout(alignment: .leading, spacing: 18))
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          heading()
          layout {
            VStack(alignment: .leading, spacing: 18) { primary() }
              .frame(maxWidth: .infinity, alignment: .leading)
            Rectangle().fill(.separator)
              .frame(width: wide ? 1 : nil, height: wide ? nil : 1)
            VStack(alignment: .leading, spacing: 18) { detail() }
              .frame(maxWidth: .infinity, alignment: .leading)
              .frame(width: wide ? columnWidth * detailFraction : nil)
          }
        }
        .padding(.horizontal, Self.inset).padding(.vertical, 16)
      }
    }
  }
}
