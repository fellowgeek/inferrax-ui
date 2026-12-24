import ImageIO
import SwiftUI
import UniformTypeIdentifiers

struct ChatImage: Codable, Identifiable, Sendable {
  let id: UUID
  let jpeg: Data

  init(url: URL) throws {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 2048,
    ]
    let data = NSMutableData()
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
      let destination = CGImageDestinationCreateWithData(
        data, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw Problem("Couldn’t open \(url.lastPathComponent) as an image.") }
    CGImageDestinationAddImage(
      destination, image,
      [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else {
      throw Problem("Couldn’t prepare the image.")
    }
    id = UUID()
    jpeg = data as Data
  }
}

struct ImageStrip: View {
  let images: [ChatImage]
  var remove: ((UUID) -> Void)?

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 10) {
        ForEach(images) { image in
          if let preview = NSImage(data: image.jpeg) {
            Image(nsImage: preview).resizable().scaledToFit()
              .frame(maxWidth: remove == nil ? 220 : 110, maxHeight: remove == nil ? 160 : 76)
              .clipShape(RoundedRectangle(cornerRadius: 8))
              .overlay(alignment: .topTrailing) {
                if let remove {
                  Button {
                    remove(image.id)
                  } label: {
                    Image(systemName: "xmark.circle.fill").symbolRenderingMode(.palette)
                      .foregroundStyle(.white, .black.opacity(0.7)).font(.title3)
                  }.buttonStyle(.plain).padding(4).accessibilityLabel("Remove image")
                }
              }
          }
        }
      }
    }.frame(height: remove == nil ? 160 : 76)
      .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
  }
}
