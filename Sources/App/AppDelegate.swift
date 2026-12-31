import AppKit
import SwiftUI

final class Delegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
  var dataWindows: [ObjectIdentifier: NSWindowController] = [:]
  var panel: Panel!
  var cardView: NSView!
  var status: NSStatusItem!
  var tab: Panel!
  var hover = Hover()
  var folded = false
  var pointerTimer: Timer?
  var clockTimer: Timer?
  var sleeping = false
  var busy = false
  var home = NSRect.zero
  var desiredHeight = initialHeight
  var ready = false
  var lockHeight: CGFloat { CGFloat(UserDefaults.standard.double(forKey: "LockedCardHeight")) }
  let pinItem = NSMenuItem(title: "临时置顶", action: #selector(togglePin), keyEquivalent: "")
  let lockItem = NSMenuItem(title: "锁定当前高度", action: #selector(toggleLock), keyEquivalent: "")
  let toggleItem = NSMenuItem(title: "收起到侧边", action: #selector(toggle), keyEquivalent: "")
  let store = Store(
    URL.applicationSupportDirectory.appending(path: "DeskList/tasks.json"), managed: true)
  func applicationDidFinishLaunching(_ note: Notification) {
    panel = Panel(
      contentRect: NSRect(x: 0, y: 0, width: 354, height: initialHeight),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.title = "Todo List"
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = true
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    let viewport = NSView(frame: NSRect(origin: .zero, size: panel.frame.size))
    viewport.wantsLayer = true
    viewport.clipsToBounds = true
    panel.animationBehavior = .none
    panel.contentView = viewport
    let hosting = NSHostingView(
      rootView: Card(
        resize: { [weak self] height in
          DispatchQueue.main.async {
            self?.desiredHeight = height
            self?.applyHeight()
          }
        }, store: store, collapse: { [weak self] in self?.setFolded(true) }
      ).environment(\.locale, Locale(identifier: "zh_CN")))
    hosting.sizingOptions = []
    cardView = hosting
    cardView.autoresizingMask = [.width, .height]
    cardView.wantsLayer = true
    cardView.frame = viewport.bounds
    viewport.addSubview(cardView)
    track(viewport)
    tab = Panel(
      contentRect: NSRect(x: 0, y: 0, width: 32, height: 66),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    tab.takesFocus = false
    tab.animationBehavior = .none
    tab.title = "展开 Todo List"
    tab.backgroundColor = .clear
    tab.isOpaque = false
    tab.hasShadow = true
    tab.hidesOnDeactivate = false
    tab.isReleasedWhenClosed = false
    tab.collectionBehavior = panel.collectionBehavior
    panel.delegate = self
    desktop()
    if panel.setFrameUsingName("Location", force: true),
      let screen = NSScreen.screens.first(where: {
        $0.frame.contains(NSPoint(x: panel.frame.midX, y: panel.frame.midY))
      })
    {
      let bounds = screen.visibleFrame
      let old = panel.frame
      let x = max(bounds.minX, min(old.minX, bounds.maxX - 354))
      let h = min(bounds.height, max(initialHeight, old.height))
      let y = max(bounds.minY, min(old.maxY - h, bounds.maxY - h))
      panel.setFrame(NSRect(x: x, y: y, width: 354, height: h), display: false)
    } else {
      reset()
    }
    panel.saveFrame(usingName: "Location")
    panel.orderFrontRegardless()
    ready = true
    status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    status.button?.image = NSImage(
      systemSymbolName: "checklist", accessibilityDescription: "Todo List")
    let menu = NSMenu()
    menu.delegate = self
    for item in [toggleItem, pinItem, lockItem] {
      item.target = self
      menu.addItem(item)
    }
    menu.addItem(withTitle: "重置位置", action: #selector(reset), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: "恢复默认排序", action: #selector(automaticOrder), keyEquivalent: "")
      .target = self
    addDataMenu(menu)
    menu.addItem(.separator())
    menu.addItem(withTitle: "退出 Todo List", action: #selector(quit), keyEquivalent: "").target = self
    status.menu = menu
    startEvents()
    if store.locked {
      DispatchQueue.main.async {
        if Dialog.ask("主文件未加载", self.store.error + "\n原件不会被空清单覆盖。", ["暂不处理", "查看历史版本"]) == 1 {
          self.history()
        }
      }
    }
  }
  func menuNeedsUpdate(_ menu: NSMenu) {
    pinItem.title = panel.level == .floating ? "解除置顶" : "临时置顶"
    lockItem.title = lockHeight > 0 ? "解锁高度" : "锁定当前高度"
  }
  @objc func togglePin() {
    if panel.level == .floating { desktop() } else { bring() }
  }
  func desktop() {
    panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    tab.level = panel.level
    if !folded { panel.orderFrontRegardless() }
    if ready { checkPointer() }
  }
  func bring() {
    setFolded(false)
    panel.level = .floating
    panel.makeKeyAndOrderFront(nil)
  }
  @objc func reset() {
    guard let f = NSScreen.screens.first?.visibleFrame else { return }
    setFolded(false, animated: false)
    let x = max(f.minX, f.maxX - panel.frame.width - 12)
    let top = min(f.maxY, max(f.maxY - 24, f.minY + panel.frame.height))
    panel.setFrameTopLeftPoint(NSPoint(x: x, y: top))
    applyHeight()
    home = panel.frame
    panel.saveFrame(usingName: "Location")
  }
  @objc func quit() { NSApp.terminate(nil) }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    bring()
    return true
  }
  func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    store.flush()
    if !store.locked && !store.error.isEmpty {
      let alert = NSAlert()
      alert.messageText = "更改未保存，仍要退出吗？"
      alert.addButton(withTitle: "取消")
      alert.addButton(withTitle: "退出")
      return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
    return .terminateNow
  }
}
