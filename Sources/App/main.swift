import AppKit
import SwiftUI

if CommandLine.arguments.dropFirst().first == "--vault" {
  do {
    try RecoveryCommand.run(Array(CommandLine.arguments.dropFirst(2)),root:URL.applicationSupportDirectory.appending(path:"DeskList"))
    exit(0)
  } catch {
    FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
    exit(1)
  }
}
let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
