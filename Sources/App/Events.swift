import AppKit
import SwiftUI

extension Delegate {
  func track(_ view: NSView) {
    view.addTrackingArea(
      NSTrackingArea(
        rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect], owner: self,
        userInfo: nil))
  }
  @objc func mouseEntered(_ event: NSEvent) {
    // Recheck after AppKit updates the window ordering at the screen edge.
    checkPointer()
    if folded && !busy { DispatchQueue.main.async { [weak self] in self?.checkPointer() } }
  }
  @objc func mouseExited(_ event: NSEvent) { checkPointer() }
  @objc func checkPointer() {
    pointerTimer?.invalidate()
    pointerTimer = nil
    guard ready, !sleeping, !busy, panel != nil, tab != nil else { return }
    let point = NSEvent.mouseLocation
    let now = ProcessInfo.processInfo.systemUptime
    let overTab = tab.frame.contains(point)
    var onTab = overTab
    if folded && overTab {
      onTab = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0) == tab.windowNumber
    }
    let editor = panel.firstResponder as? NSTextView
    let typing =
      panel.isKeyWindow && (editor?.hasMarkedText() == true || now - panel.lastTyped < 1.0)
    let temporary =
      NSEvent.pressedMouseButtons != 0 || panel.attachedSheet != nil
      || !(panel.childWindows ?? []).isEmpty || NSApp.modalWindow != nil || typing
    let protect =
      temporary
      || (!folded && (panel.level == .floating || store.taskIndex(at: .now).hasRush))
    if let target = hover.update(
      now: now, folded: folded, onTab: folded && onTab,
      onCard: panel.frame.contains(point), protected: protect)
    {
      setFolded(target)
    } else if !folded, let exit = hover.exited {
      armPointer(after: max(0.02, 5 - (now - exit)))
    } else if temporary && ((!folded && !panel.frame.contains(point)) || (folded && onTab)) {
      armPointer(after: 1.05)
    }
  }
  func armPointer(after seconds: TimeInterval) {
    let timer = Timer(
      timeInterval: seconds, target: self, selector: #selector(checkPointer), userInfo: nil,
      repeats: false)
    pointerTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
  func startEvents() {
    store.onChange = { [weak self] in
      DispatchQueue.main.async { self?.clockChanged() }
    }
    let center = NotificationCenter.default
    for name in [
      Notification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged,
    ] {
      center.addObserver(self, selector: #selector(clockNotification(_:)), name: name, object: nil)
    }
    center.addObserver(
      self, selector: #selector(flushEdits), name: NSControl.textDidEndEditingNotification,
      object: nil)
    center.addObserver(
      self, selector: #selector(flushEdits), name: NSText.didEndEditingNotification, object: nil)
    center.addObserver(
      self, selector: #selector(flushEdits), name: NSApplication.willTerminateNotification,
      object: nil)
    let workspace = NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
      workspace.addObserver(self, selector: #selector(sleepNow), name: name, object: nil)
    }
    for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
      workspace.addObserver(self, selector: #selector(wakeNow), name: name, object: nil)
    }
    clockChanged()
  }
  @objc func clockNotification(_ note: Notification) { clockChanged() }
  @objc func flushEdits(_ note: Notification) { store.flush() }
  func windowDidResignKey(_ note: Notification) {
    store.flush()
    checkPointer()
  }
  func applicationWillResignActive(_ note: Notification) { store.flush() }
  @objc func sleepNow(_ note: Notification) {
    sleeping = true
    store.flush()
    clockTimer?.invalidate()
    pointerTimer?.invalidate()
  }
  @objc func wakeNow(_ note: Notification) {
    sleeping = false
    hover = Hover()
    clockChanged()
  }
  @objc func clockChanged() {
    refreshClock()
    checkPointer()
  }
  func windowDidChangeOcclusionState(_ notification: Notification) {
    guard ready, notification.object as? NSWindow === panel, !folded, !busy else { return }
    if panel.occlusionState.contains(.visible) {
      refreshClock()
    } else {
      scheduleClock()
    }
  }

  func refreshClock() {
    guard !sleeping else { return }
    let now = Date()
    store.now = now
    store.maintain(now)
    scheduleClock()
  }

  func scheduleClock() {
    // Start from the last displayed instant so a deadline crossed during a
    // window animation is still scheduled, even if it is already in the past.
    let now = store.now
    clockTimer?.invalidate()
    guard !sleeping else { return }
    let dates = store.taskIndex(at: now).dates
    let next = RefreshPlan.next(
      now: now, folded: folded, dates: dates,
      visible: panel.occlusionState.contains(.visible))
    let timer = Timer(
      fireAt: next, interval: 0, target: self, selector: #selector(clockChanged), userInfo: nil,
      repeats: false)
    clockTimer = timer
    RunLoop.main.add(timer, forMode: .common)
  }
}
