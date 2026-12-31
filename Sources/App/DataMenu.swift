import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum Dialog {
  @discardableResult static func ask(
    _ title: String, _ body: String = "", _ choices: [String] = ["好"]
  ) -> Int {
    let a = NSAlert()
    a.messageText = title
    a.informativeText = body
    for label in choices { a.addButton(withTitle: label) }
    if let cancel = a.buttons.first(where: { $0.title == "取消" }) { cancel.keyEquivalent = "\u{1b}" }
    NSApp.activate(ignoringOtherApps: true)
    return a.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
  }
}

extension Delegate {
  func addDataMenu(_ menu: NSMenu) {
    let at = max(0, menu.numberOfItems - 1)
    menu.insertItem(.separator(), at: at)
    menu.insertItem(withTitle: "最近删除…", action: #selector(openTrash), keyEquivalent: "", at: at + 1)
      .target = self
    let parent = menu.insertItem(withTitle: "数据管理", action: nil, keyEquivalent: "", at: at + 2)
    let sub = NSMenu()
    for (title, selector) in [
      ("立即备份", #selector(backupNow)), ("历史版本与恢复…", #selector(history)),
      ("导出数据…", #selector(exportData)), ("导入数据…", #selector(importData)),
      ("打开数据目录", #selector(folder)), ("存储状态…", #selector(storageStatus)),
    ] {
      if title == "导出数据…" || title == "打开数据目录" { sub.addItem(.separator()) }
      sub.addItem(withTitle: title, action: selector, keyEquivalent: "").target = self
    }
    parent.submenu = sub
    menu.insertItem(.separator(), at: at + 3)
  }
  func showWindow<V: View>(_ title: String, _ view: V) {
    if let existing = NSApp.windows.first(where: { $0.title == title && $0.isVisible }) {
      NSApp.activate(ignoringOtherApps: true)
      existing.makeKeyAndOrderFront(nil)
      return
    }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 600, height: 485),
      styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false
    )
    window.title = title
    window.isReleasedWhenClosed = false
    window.minSize = NSSize(width: 525, height: 390)
    let host = NSHostingView(rootView: view.environment(\.locale, Locale(identifier: "zh_CN")))
    host.sizingOptions = []
    window.contentView = host
    window.center()
    let controller = NSWindowController(window: window)
    dataWindows[ObjectIdentifier(window)] = controller
    window.delegate = self
    NSApp.activate(ignoringOtherApps: true)
    controller.showWindow(nil)
    window.makeKeyAndOrderFront(nil)
  }
  func windowWillClose(_ notification: Notification) {
    if let w = notification.object as? NSWindow {
      dataWindows.removeValue(forKey: ObjectIdentifier(w))
    }
  }
  @objc func openTrash() { showWindow("最近删除", TrashView(store: store)) }
  @objc func history() {
    showWindow("历史版本与恢复", HistoryView(store: store))
  }
  @objc func folder() { NSWorkspace.shared.open(store.root) }
  @objc func backupNow() {
    do {
      try store.access { v in
        try v.archives.scan()
        try v.backup()
      }
      Dialog.ask("备份已验证", "内容与最新快照相同时会复用已有快照。")
    } catch { Dialog.ask("备份失败", error.localizedDescription) }
  }
  @objc func storageStatus() {
    do {
      let report = try store.access { v in
        try v.archives.scan()
        let a = v.archives
        let fm = ByteCountFormatter()
        func size(_ n: Int) -> String { fm.string(fromByteCount: Int64(n)) }
        let bytes = (try? v.file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        var total = 0
        var ids = Set<UInt64>()
        for entry in a.entries {
          let attrs = try FileManager.default.attributesOfItem(atPath: a.location(entry).path)
          if let inode = attrs[.systemFileNumber] as? NSNumber,
            ids.insert(inode.uint64Value).inserted
          {
            total += entry.bytes
          }
        }
        let last = a.entries.first?.timestamp.formatted(date: .numeric, time: .standard) ?? "暂无"
        let modified =
          (try? v.file.resourceValues(forKeys: [.contentModificationDateKey])
          .contentModificationDate)?.formatted(date: .numeric, time: .standard) ?? "未知"
        let snapshots = a.entries.filter { $0.kind == "snapshots" }.count
        let daily = a.entries.filter { $0.kind == "daily" }.count
        return """
          最近保存    \(modified)
          最近备份    \(last)

          主文件    \(size(bytes))
          已验证备份    \(size(total)) / \(size(a.budget))
          历史快照    \(snapshots) / 5
          每日备份    \(daily) 份 · 保留 7 天
          未通过校验    \(a.invalid.count) 份
          """ + (total > a.budget ? "\n保护副本超出预算，已优先保留可恢复数据。" : "")
      }
      Dialog.ask(store.locked ? "主数据已保护" : "本地存储与自动备份", report)
    } catch { Dialog.ask("存储状态异常", error.localizedDescription) }
  }
  @objc func exportData() {
    guard !store.locked else {
      Dialog.ask("请先恢复主数据")
      return
    }
    let n = Dialog.ask(
      "导出本地数据", "JSON 含任务、草稿和最近删除，可重新导入。Markdown 只导出待办和已完成任务。两者均为明文。", ["JSON", "Markdown", "取消"])
    guard n == 0 || n == 1 else { return }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [n == 0 ? .json : UTType(filenameExtension: "md") ?? .plainText]
    panel.nameFieldStringValue = n == 0 ? "DeskList.json" : "DeskList.md"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard
      !url.resolvingSymlinksInPath().path.hasPrefix(store.root.resolvingSymlinksInPath().path + "/")
    else {
      Dialog.ask("请选择应用数据目录以外的位置")
      return
    }
    do {
      try Archives.write(n == 0 ? Codec.encode(store.data) : Recovery.markdown(store.data), to: url)
    } catch { Dialog.ask("导出失败", error.localizedDescription) }
  }
  @objc func importData() {
    NSApp.activate(ignoringOtherApps: true)
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json, .gzip]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let loaded = try Recovery.read(url)
      showWindow("导入预览 · " + url.lastPathComponent, PreviewView(store: store, source: loaded))
    } catch { Dialog.ask("无法导入，原数据未修改", error.localizedDescription) }
  }
}
