import SwiftUI

/// Lightweight, offline lexical highlighting. Unmatched text keeps the system foreground.
enum SnippetStyle {
  private static let keywords = Set(
    """
    abstract actor and as async await break case catch class const continue def defer do elif else enum
    export extends false final finally fn for from func function guard if impl import in interface is let
    match mod new nil none not null of or package pass private protocol public raise return self static
    struct switch this throw throws true try type typealias undefined use var void while with yield
    select insert into values delete update create table where join on group by order desc asc limit
    """.split(whereSeparator: \.isWhitespace).map(String.init))

  // Match strings before treating comment markers inside them as syntax.
  private static func lexer(comment: String) -> NSRegularExpression {
    let pattern =
      #"(\"(?:[^\"\\\n]|\\.)*\"|'(?:[^'\\\n]|\\.)*'|`[^`\n]*`)|("# + comment
      + #")|(\b(?:0x[\da-fA-F]+|\d+(?:\.\d+)?)\b)|([a-zA-Z_$][a-zA-Z_$0-9]*)((?=\s*\())?"#
    return try! NSRegularExpression(pattern: pattern)
  }
  private static let slash = lexer(comment: #"//[^\n]*|/\*[\s\S]*?\*/"#)
  private static let hash = lexer(comment: #"#[^\n]*"#)
  private static let sql = lexer(comment: #"--[^\n]*|/\*[\s\S]*?\*/"#)

  static func highlight(_ code: String, language: String, dark: Bool) -> AttributedString {
    let matcher: NSRegularExpression
    switch language.lowercased() {
    case "text", "plain", "plaintext", "output", "log": return AttributedString(code)
    case "shell", "sh", "zsh", "bash", "py", "python", "rb", "ruby", "yaml", "yml", "toml", "r":
      matcher = hash
    case "sql", "lua": matcher = sql
    default: matcher = slash
    }
    let string =
      dark
      ? NSColor(red: 1, green: 0.69, blue: 0.51, alpha: 1)
      : NSColor(red: 0.66, green: 0.19, blue: 0.11, alpha: 1)
    let comment = dark ? NSColor(white: 0.66, alpha: 1) : NSColor(white: 0.38, alpha: 1)
    let number =
      dark
      ? NSColor(red: 0.43, green: 0.84, blue: 0.79, alpha: 1)
      : NSColor(red: 0.02, green: 0.41, blue: 0.39, alpha: 1)
    let keyword =
      dark
      ? NSColor(red: 0.94, green: 0.57, blue: 0.87, alpha: 1)
      : NSColor(red: 0.56, green: 0.12, blue: 0.57, alpha: 1)
    let symbol = dark ? NSColor(Color.nightBlue) : NSColor(Color.inkBlue)
    let result = NSMutableAttributedString(string: code)
    matcher.enumerateMatches(in: code, range: NSRange(location: 0, length: result.length)) {
      match, _, _ in
      guard let match else { return }
      let color: NSColor
      if match.range(at: 1).location != NSNotFound {
        color = string
      } else if match.range(at: 2).location != NSNotFound {
        color = comment
      } else if match.range(at: 3).location != NSNotFound {
        color = number
      } else {
        let word = (result.string as NSString).substring(with: match.range)
        if keywords.contains(word.lowercased()) {
          color = keyword
        } else if match.range(at: 5).location != NSNotFound || word.first?.isUppercase == true {
          color = symbol
        } else {
          return
        }
      }
      result.addAttribute(.foregroundColor, value: color, range: match.range)
    }
    return (try? AttributedString(result, including: \.appKit)) ?? AttributedString(code)
  }
}
