import SwiftUI

@main @MainActor
final class Application: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let workspace = Workspace()
  private var window: NSWindow!
  private var item: NSStatusItem!

  static func main() {
    let app = NSApplication.shared
    if Bundle.main.bundleIdentifier == "com.inferrax-ui.mac" {
      migratePreferences(into: .standard)
    }
    let delegate = Application()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
  }

  // 0.3.3 used a different preferences domain. Preserve any choices already
  // made under the new ID, and leave the old domain intact for rollback.
  static func migratePreferences(
    into defaults: UserDefaults, from domain: String = "com.inferrax.mac"
  ) {
    let marker = "migratedPreferencesFrom033"
    guard !defaults.bool(forKey: marker) else { return }
    if let previous = defaults.persistentDomain(forName: domain) {
      for key in ["configuration", "model", "imports"] where defaults.object(forKey: key) == nil {
        if let value = previous[key] { defaults.set(value, forKey: key) }
      }
    }
    defaults.set(true, forKey: marker)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    makeMenu()
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = Monogram.menuBarIcon()
    item.button?.toolTip = "Inferrax UI"
    item.button?.target = self
    item.button?.action = #selector(statusClick)
    item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

    let frame = NSRect(x: 0, y: 0, width: 840, height: 650)
    window = NSWindow(
      contentRect: frame,
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.title = "Inferrax UI"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    let toolbar = NSToolbar(identifier: "InferraxTitleBar")
    window.titlebarSeparatorStyle = .none
    window.toolbar = toolbar
    window.toolbarStyle = .unified
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.isMovableByWindowBackground = true
    window.minSize = NSSize(width: 590, height: 510)
    window.collectionBehavior = [.moveToActiveSpace, .fullScreenPrimary]
    window.contentView = NSHostingView(rootView: Shell(space: workspace).ignoresSafeArea())
    window.center()
    window.setFrameAutosaveName("Inferrax Main")
    let event = NSAppleEventManager.shared().currentAppleEvent
    if !Self.isLoginLaunch(event) { show() }
    workspace.startServerIfConfigured()
  }

  func windowDidChangeOcclusionState(_ notification: Notification) {
    workspace.windowVisible = window.occlusionState.contains(.visible)
  }

  static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
    event?.eventID == kAEOpenApplication
      && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue
        == keyAELaunchedAsLogInItem
  }

  @objc private func statusClick() {
    if NSApp.currentEvent?.type == .rightMouseUp, let button = item.button {
      let menu = NSMenu()
      menu.addItem(withTitle: "Open Inferrax UI", action: #selector(show), keyEquivalent: "")
        .target =
        self
      menu.addItem(withTitle: "New Chat", action: #selector(newChat), keyEquivalent: "n").target =
        self
      menu.addItem(withTitle: "Local API", action: #selector(api), keyEquivalent: "").target = self
      menu.addItem(withTitle: "About Inferrax UI", action: #selector(about), keyEquivalent: "")
        .target = self
      menu.addItem(.separator())
      menu.addItem(
        withTitle: "Quit Inferrax UI", action: #selector(NSApplication.terminate(_:)),
        keyEquivalent: "q")
      menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 4), in: button)
    } else {
      workspace.panel = .chat
      show()
    }
  }

  @objc func show() {
    NSApp.activate(ignoringOtherApps: true)
    window.deminiaturize(nil)
    window.makeKeyAndOrderFront(nil)
  }
  @objc private func newChat() {
    workspace.open()
    show()
  }
  @objc private func api() {
    workspace.panel = .api
    show()
  }
  @objc private func about() {
    show()
    workspace.showAbout = true
  }
  @objc private func settings() {
    workspace.panel = .settings
    show()
  }

  private func makeMenu() {
    let bar = NSMenu()
    let actions = NSMenu()
    bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = actions
    actions.addItem(withTitle: "About Inferrax UI", action: #selector(about), keyEquivalent: "")
      .target = self
    actions.addItem(withTitle: "New Chat", action: #selector(newChat), keyEquivalent: "n").target =
      self
    actions.addItem(withTitle: "Settings", action: #selector(settings), keyEquivalent: ",").target =
      self
    actions.addItem(
      withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    actions.addItem(
      withTitle: "Quit Inferrax UI", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q"
    )
    let edit = NSMenu(title: "Edit")
    bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
    for (title, selector, key) in [
      ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"),
      ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
    ] {
      edit.addItem(withTitle: title, action: Selector(selector), keyEquivalent: key)
    }
    NSApp.mainMenu = bar
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func applicationWillTerminate(_ notification: Notification) { workspace.quit() }
}
