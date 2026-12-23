import SwiftUI

/// Foundation parses inline attributes and supplies the surrounding block structure.
/// SwiftUI Text alone only displays the inline attributes.
struct MarkdownBlock: Equatable {
  var text = AttributedString()
  var heading: Int?
  var quotation = false
  var divider = false
  var marker: String?
  var depth = 0
  var columns: [PresentationIntent.TableColumn.Alignment] = []
  var cells: [[AttributedString]] = []

  static func parse(_ source: String) -> [Self] {
    guard
      let document = try? AttributedString(markdown: source),
      !document.characters.isEmpty
    else { return [Self(text: AttributedString(source))] }

    var blocks: [Self] = []
    var tableID: Int?
    var lastItem: Int?
    for (intent, range) in document.runs[\.presentationIntent] {
      var block = Self(text: inline(AttributedString(document[range])))
      var row = 0
      var column = 0
      var item: Int?
      var ordinal: Int?
      var inTable = false
      // Components are ordered from innermost to outermost.
      for component in intent?.components ?? [] {
        switch component.kind {
        case .header(let level): block.heading = level
        case .blockQuote: block.quotation = true
        case .thematicBreak: block.divider = true
        case .listItem(let number):
          block.depth += 1
          if item == nil {
            item = component.identity
            ordinal = number
          }
        case .orderedList:
          if block.depth == 1, let ordinal { block.marker = "\(ordinal)." }
        case .unorderedList:
          if block.depth == 1 { block.marker = "•" }
        case .tableCell(let index): column = index
        case .tableRow(let index): row = index
        case .table(let columns):
          // Don't expand a sparse model-generated table into an unbounded grid of views.
          guard !columns.isEmpty, row < 4096 / columns.count else {
            return [Self(text: AttributedString(source))]
          }
          if tableID != component.identity {
            tableID = component.identity
            blocks.append(Self(columns: columns.map(\.alignment)))
          }
          let index = blocks.count - 1
          // Empty cells have no text run. Fill them before assigning visible cells.
          while blocks[index].cells.count <= row {
            blocks[index].cells.append(Array(repeating: AttributedString(), count: columns.count))
          }
          if columns.indices.contains(column) {
            blocks[index].cells[row][column] = block.text
          }
          inTable = true
        default: break
        }
      }
      if !inTable {
        if let item, item == lastItem { block.marker = nil }
        lastItem = item
        blocks.append(block)
      }
    }
    return blocks
  }

  private static func inline(_ text: AttributedString) -> AttributedString {
    var result = text
    result.presentationIntent = nil
    for run in text.runs {
      if run.inlinePresentationIntent?.contains(.code) == true {
        result[run.range].font = .system(size: 14, design: .monospaced)
        result[run.range].backgroundColor = Color.primary.opacity(0.08)
      }
      if let url = run.link, !["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") {
        result[run.range].link = nil
      }
    }
    return result
  }
}

struct MarkdownBody: View, Equatable {
  let source: String

  var body: some View {
    let blocks = MarkdownBlock.parse(source)
    VStack(alignment: .leading, spacing: 0) {
      ForEach(blocks.indices, id: \.self) { index in
        let block = blocks[index]
        blockView(block)
          .padding(.top, index == 0 ? 0 : block.heading != nil ? 16 : block.depth > 0 ? 6 : 10)
      }
    }
    .font(.system(size: 15))
    .lineSpacing(4)
    .textSelection(.enabled)
  }

  @ViewBuilder private func blockView(_ block: MarkdownBlock) -> some View {
    if block.divider {
      Divider()
    } else if !block.cells.isEmpty {
      table(block)
    } else {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        if block.depth > 0 {
          Text(verbatim: block.marker ?? "").foregroundStyle(Color.detail)
            .frame(minWidth: 16, alignment: .trailing)
        }
        if let level = block.heading {
          Text(block.text)
            .font(
              .system(
                size: level == 1 ? 24 : level == 2 ? 21 : level == 3 ? 18 : 16, weight: .semibold)
            )
            .accessibilityAddTraits(.isHeader)
        } else {
          Text(block.text)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .padding(.leading, CGFloat(max(0, block.depth - 1)) * 18)
      .padding(.leading, block.quotation ? 14 : 0)
      .padding(.vertical, block.quotation ? 4 : 0)
      .overlay(alignment: .leading) {
        if block.quotation { Capsule().fill(.tint.opacity(0.7)).frame(width: 3) }
      }
    }
  }

  private func table(_ block: MarkdownBlock) -> some View {
    ScrollView(.horizontal) {
      Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
        ForEach(block.cells.indices, id: \.self) { row in
          GridRow(alignment: .top) {
            ForEach(block.columns.indices, id: \.self) { column in
              let alignment: HorizontalAlignment =
                block.columns[column] == .right
                ? .trailing : block.columns[column] == .center ? .center : .leading
              Text(block.cells[row][column])
                .fontWeight(row == 0 ? .semibold : .regular)
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                  maxWidth: 320, maxHeight: .infinity,
                  alignment: Alignment(horizontal: alignment, vertical: .top)
                )
                .padding(.horizontal, 14).padding(.vertical, 9)
            }
          }
          .background(Color.primary.opacity(row == 0 ? 0.07 : row.isMultiple(of: 2) ? 0.03 : 0))
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.primary.opacity(0.14)))
    }
  }
}
