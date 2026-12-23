import SwiftUI

/// Adapted from the Inferrax logo by Erfan Zare Chavoshi (MIT).
struct Monogram: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    for points in [
      [(0, 25), (20, 0), (20, 25)],
      [
        (0, 48), (20, 28), (20, 73), (30, 73), (49, 50), (21, 15), (21, 0), (43, 0), (62, 23),
        (81, 0), (100, 0), (37, 90), (0, 90),
      ],
      [(42, 90), (100, 6), (100, 20), (76, 54), (100, 90), (78, 90), (64, 70), (51, 90)],
    ] {
      for (i, p) in points.enumerated() {
        let point = CGPoint(
          x: rect.minX + rect.width * CGFloat(p.0) / 100,
          y: rect.minY + rect.height * CGFloat(p.1) / 90)
        if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
      }
      path.closeSubpath()
    }
    return path
  }

  @MainActor static func menuBarIcon() -> NSImage {
    let size = NSSize(width: 17, height: 15)
    let image = NSImage(size: size, flipped: true) { rect in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      context.addPath(Monogram().path(in: rect).cgPath)
      context.setFillColor(NSColor.black.cgColor)
      context.fillPath()
      return true
    }
    image.isTemplate = true
    return image
  }
}

extension Color {
  static let detail = Color.primary.opacity(0.73)
  static let inkBlue = Color(red: 0.025, green: 0.27, blue: 0.64)
  static let ocean = Color(red: 0.10, green: 0.43, blue: 0.93)
  static let nightBlue = Color(red: 0.37, green: 0.72, blue: 1)
}
