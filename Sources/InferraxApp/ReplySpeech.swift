import Foundation
import Observation

@MainActor @Observable
final class ReplySpeech {
  private(set) var messageID: UUID?
  private var process: Process?

  static func spokenText(_ markdown: String) -> String {
    ChatPart.parse(markdown).compactMap { part -> String? in
      guard case .prose(let text) = part else { return nil }
      guard let parsed = try? AttributedString(markdown: text) else { return text }
      return String(parsed.characters)
    }.joined(separator: "\n")
  }

  func toggle(_ message: Message, onError: @escaping @MainActor (String) -> Void) {
    let wasPlaying = messageID == message.id
    stop()
    guard !wasPlaying else { return }
    let text = Self.spokenText(message.content)
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      onError("There’s no text outside code blocks to read aloud.")
      return
    }
    do {
      // An anonymous file keeps long replies out of process arguments and avoids blocking on a pipe.
      guard let file = tmpfile() else { throw CocoaError(.fileWriteUnknown) }
      defer { fclose(file) }
      let input = FileHandle(fileDescriptor: fileno(file), closeOnDealloc: false)
      try input.write(contentsOf: Data(text.utf8))
      try input.seek(toOffset: 0)
      let child = Process()
      child.executableURL = URL(fileURLWithPath: "/usr/bin/say")
      child.standardInput = input
      child.terminationHandler = { [weak self] finished in
        Task { @MainActor in
          guard let self, self.process === finished else { return }
          self.process = nil
          self.messageID = nil
          if finished.terminationStatus != 0 { onError("macOS couldn’t read this reply aloud.") }
        }
      }
      try child.run()
      process = child
      messageID = message.id
    } catch { onError("Couldn’t start speech. \(error.localizedDescription)") }
  }

  func stop() {
    if let process, process.isRunning { process.terminate() }
    process = nil
    messageID = nil
  }
}
