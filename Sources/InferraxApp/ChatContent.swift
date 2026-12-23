import SwiftUI

enum ChatPart: Equatable {
  case prose(String)
  case block(language: String, source: String)

  // Keep the original source separate from its rendered presentation, including
  // incomplete fenced blocks from streaming or interrupted replies.
  static func parse(_ text: String) -> [Self] {
    let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    var parts: [Self] = []
    var paragraph: [Substring] = []
    var i = 0
    func flush() {
      let body = paragraph.joined(separator: "\n").trimmingCharacters(in: .newlines)
      if !body.isEmpty { parts.append(.prose(body)) }
      paragraph.removeAll(keepingCapacity: true)
    }
    while i < lines.count {
      let line = lines[i]
      let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
      if let mark = trimmed.first, mark == "`" || mark == "~" {
        let fence = trimmed.prefix(while: { $0 == mark })
        let info = trimmed.dropFirst(fence.count)
        if fence.count >= 3 && !(mark == "`" && info.contains("`")) {
          flush()
          let language = info.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
          i += 1
          let start = i
          while i < lines.count {
            let candidate = lines[i].trimmingCharacters(in: .whitespaces)
            if candidate.hasPrefix(fence) && candidate.allSatisfy({ $0 == mark }) { break }
            i += 1
          }
          parts.append(.block(language: language, source: lines[start..<i].joined(separator: "\n")))
          if i < lines.count { i += 1 }
          continue
        }
      }
      func indented(_ line: Substring) -> Bool { line.hasPrefix("    ") || line.hasPrefix("\t") }
      if indented(line) && (i == 0 || lines[i - 1].isEmpty) {
        flush()
        var code: [Substring] = []
        while i < lines.count && (indented(lines[i]) || lines[i].isEmpty) {
          code.append(lines[i].dropFirst(lines[i].first == "\t" ? 1 : 4))
          i += 1
        }
        while code.last?.isEmpty == true { code.removeLast() }
        parts.append(.block(language: "", source: code.joined(separator: "\n")))
      } else {
        paragraph.append(line)
        i += 1
      }
    }
    flush()
    return parts
  }
}

struct ChatContent: View {
  let text: String
  let streaming: Bool
  var user = false

  var body: some View {
    let parts = ChatPart.parse(text)
    VStack(alignment: .leading, spacing: 12) {
      ForEach(parts.indices, id: \.self) { index in
        switch parts[index] {
        case .prose(let body):
          if user {
            Text(verbatim: body).font(.system(size: 15)).lineSpacing(3).textSelection(.enabled)
          } else {
            MarkdownBody(source: body).equatable()
          }
        case .block(let language, let source):
          CodeBlock(
            language: language, source: source, streaming: streaming && index == parts.count - 1
          )
          .equatable()
        }
      }
    }
  }

}

private struct CodeBlock: View, Equatable {
  let language: String
  let source: String
  let streaming: Bool
  @Environment(\.colorScheme) private var scheme
  nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.language == rhs.language && lhs.source == rhs.source && lhs.streaming == rhs.streaming
  }

  private var title: String {
    switch language.lowercased() {
    case "": "Code"
    case "py", "python": "Python"
    case "js", "javascript": "JavaScript"
    case "ts", "typescript": "TypeScript"
    case "c++", "cpp": "C++"
    case "csharp", "cs": "C#"
    case "sh", "shell": "Shell"
    case "php", "css", "sql", "json", "yaml", "xml", "html", "http": language.uppercased()
    default: language.prefix(1).uppercased() + language.dropFirst()
    }
  }

  var body: some View {
    let dark = scheme == .dark
    VStack(spacing: 0) {
      HStack(spacing: 7) {
        Image(systemName: "chevron.left.forwardslash.chevron.right")
        Text(verbatim: title).fontWeight(.medium).lineLimit(1)
        Spacer()
        CopyButton(text: source, title: "Copy code")
      }
      .padding(.leading, 14).padding(.trailing, 6).frame(height: 36)
      .foregroundStyle(Color.detail).background(Color.primary.opacity(0.04))
      Divider()
      ScrollView(.horizontal) {
        Group {
          if source.utf8.count > (streaming ? 8192 : 100_000) {
            Text(verbatim: source)
          } else {
            Text(SnippetStyle.highlight(source, language: language, dark: dark))
          }
        }
        .font(.system(size: 13.5, design: .monospaced))
        .fixedSize(horizontal: true, vertical: true)
        .lineSpacing(4).textSelection(.enabled)
        .padding(.horizontal, 15).padding(.vertical, 13)
      }.frame(maxWidth: .infinity, alignment: .leading)
    }
    .background(dark ? Color(white: 0.10) : Color(red: 0.962, green: 0.969, blue: 0.98))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.primary.opacity(0.11)))
  }
}
