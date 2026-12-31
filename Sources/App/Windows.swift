import AppKit
import SwiftUI

extension Delegate {
  @objc func toggleLock() {
    UserDefaults.standard.set(
      lockHeight > 0 ? 0.0 : Double(panel.frame.height), forKey: "LockedCardHeight")
    applyHeight()
  }
  @objc func automaticOrder() { store.resetOrder() }
  func applyHeight() {
    guard ready, !busy, !folded, let f = panel.screen?.visibleFrame else { return }
    let old = panel.frame
    let h = min(f.height, max(333, lockHeight > 0 ? lockHeight : desiredHeight))
    guard abs(old.height - h) > 0.5 else { return }
    let y = max(f.minY, min(f.maxY - h, old.maxY - h))
    let frame = NSRect(x: old.minX, y: y, width: 354, height: h)
    panel.setFrame(frame, display: true)
    cardView.frame = panel.contentView!.bounds
    panel.saveFrame(usingName: "Location")
  }
  func windowDidMove(_ notification: Notification) {
    guard notification.object as? NSWindow === panel, !busy, !folded, panel.isVisible else {
      return
    }
    panel.saveFrame(usingName: "Location")
    checkPointer()
  }
  func positionTab() -> NSPoint {
    let f =
      (NSScreen.screens.first { $0.frame.contains(NSPoint(x: home.midX, y: home.midY)) }
      ?? NSScreen.screens[0]).visibleFrame
    let left = home.midX < f.midX
    tab.contentView = NSHostingView(
      rootView: EdgeTab(store: store, left: left, expand: { [weak self] in self?.setFolded(false) })
    )
    tab.contentView?.focusRingType = .none
    track(tab.contentView!)
    tab.setFrameOrigin(
      NSPoint(x: left ? f.minX + 2 : f.maxX - 34, y: min(max(f.minY, home.midY - 33), f.maxY - 66)))
    return NSPoint(x: left ? f.minX : f.maxX - home.width, y: home.minY)
  }
  @objc func toggle() { setFolded(!folded) }
  func setFolded(_ value: Bool, animated: Bool = true) {
    guard !busy, value != folded else { return }
    busy = true
    store.flush()
    folded = value
    refreshClock()
    toggleItem.title = value ? "展开 Todo List" : "收起到侧边"
    if value {
      panel.makeFirstResponder(nil)
      home = panel.frame
      panel.saveFrame(usingName: "Location")
      if panel.level == .floating {
        panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
      }
      tab.level = panel.level
    }
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let edge =
      value
      ? positionTab()
      : NSPoint(
        x: tab.frame.midX < home.midX ? tab.frame.minX - 2 : tab.frame.maxX + 2 - home.width,
        y: home.minY)
    let direction: CGFloat = tab.frame.midX < home.midX ? -1 : 1
    let slide = NSPoint(x: direction * (home.width - tab.frame.width), y: 0)
    let hiddenOrigin = reduce ? home.origin : edge
    let hiddenOffset = reduce ? NSPoint.zero : slide
    hover = Hover(blocked: value && tab.frame.contains(NSEvent.mouseLocation))
    if value {
      tab.alphaValue = 0
      tab.orderFrontRegardless()
    } else {
      panel.alphaValue = 0
      panel.setFrameOrigin(hiddenOrigin)
      cardView.setFrameOrigin(hiddenOffset)
      panel.orderFrontRegardless()
    }
    let duration = animated ? (reduce ? 0.15 : 0.28) : 0
    let destination = value ? hiddenOffset : NSPoint.zero
    let delta = cardView.frame.minX - destination.x
    cardView.setFrameOrigin(destination)
    if duration > 0 && !reduce {
      let move = CABasicAnimation(keyPath: "position.x")
      move.isAdditive = true
      move.fromValue = delta
      move.toValue = 0
      move.duration = duration
      move.timingFunction = CAMediaTimingFunction(name: value ? .easeInEaseOut : .easeOut)
      cardView.layer?.add(move, forKey: "slide")
    }
    NSAnimationContext.runAnimationGroup { ctx in
      ctx.duration = duration
      ctx.timingFunction = CAMediaTimingFunction(name: value ? .easeInEaseOut : .easeOut)
      panel.animator().setFrameOrigin(value ? hiddenOrigin : home.origin)
      panel.animator().alphaValue = value ? 0 : 1
      tab.animator().alphaValue = value ? 1 : 0
    } completionHandler: { [self] in
      if value { panel.orderOut(nil) } else { tab.orderOut(nil) }
      cardView.setFrameOrigin(.zero)
      panel.setFrameOrigin(home.origin)
      busy = false
      // The panel was still ordered out when the expansion began.
      if !value { scheduleClock() }
      applyHeight()
      checkPointer()
    }
  }
  func windowDidChangeScreen(_ notification: Notification) {
    guard notification.object as? NSWindow === panel else { return }
    guard ready, !busy else { return }
    DispatchQueue.main.async { [weak self] in self?.applyHeight() }
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    guard panel != nil, !busy, tab != nil else { return }
    applyHeight()
    if !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
      reset()
    } else if folded {
      _ = positionTab()
    }
  }
}
