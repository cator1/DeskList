import AppKit
import SwiftUI

enum References {
  static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
  static func urls(_ text: String) -> [URL] {
    var output = [URL]()
    for raw in text.components(separatedBy: .newlines) {
      let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      let path = line.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
      let local = (path as NSString).expandingTildeInPath
      if local.hasPrefix("/") && !local.hasPrefix("//") {
        output.append(URL(fileURLWithPath: local, isDirectory: false))
        continue
      }
      if line.hasPrefix("file:///"), let u = URL(string: line) {
        output.append(u)
        continue
      }
      for m in detector?.matches(in: line, range: NSRange(line.startIndex..., in: line)) ?? [] {
        if let u = m.url, ["https", "http"].contains(u.scheme?.lowercased() ?? ""), u.host != nil {
          output.append(u)
        }
      }
    }
    var seen = Set<URL>()
    return output.filter { seen.insert($0).inserted }
  }
  static func open(_ url: URL) {
    if !url.isFileURL {
      NSWorkspace.shared.open(url)
      return
    }
    let file = url.resolvingSymlinksInPath()
    var directory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: file.path, isDirectory: &directory) else {
      let alert = NSAlert()
      alert.messageText = "找不到文件或文件夹"
      alert.informativeText = file.path
      alert.runModal()
      return
    }
    let docs = [
      "pdf", "txt", "md", "docx", "doc", "xlsx", "pptx", "pages", "numbers", "key", "png", "jpg",
      "jpeg", "heic", "rtf", "csv",
    ]
    if directory.boolValue && !NSWorkspace.shared.isFilePackage(atPath: file.path) {
      NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: file.path)
    } else if !directory.boolValue && docs.contains(file.pathExtension.lowercased())
      && !FileManager.default.isExecutableFile(atPath: file.path)
    {
      NSWorkspace.shared.open(file)
    } else {
      NSWorkspace.shared.activateFileViewerSelecting([file])
    }
  }
}
