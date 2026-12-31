import AppKit
import SwiftUI

final class Panel: NSPanel {
  var lastTyped = -100.0
  override func sendEvent(_ event: NSEvent) {
    if event.type == .keyDown { lastTyped = ProcessInfo.processInfo.systemUptime }
    super.sendEvent(event)
  }
  var takesFocus = true
  override var canBecomeKey: Bool { takesFocus }
  override var canBecomeMain: Bool { takesFocus }
}
