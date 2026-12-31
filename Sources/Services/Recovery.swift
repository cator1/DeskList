import Foundation

enum Recovery {
  static func merge(_ item: Item, into current: ListData, copy: Bool) -> ListData {
    var data = current
    var task = item
    if copy {
      task.id = UUID()
      task.rank = nil
      task.rankedGroup = nil
    }
    data.trash.removeAll { $0.id == task.id }
    if let i = data.items.firstIndex(where: { $0.id == task.id }) {
      data.items[i] = task
    } else {
      data.items.insert(task, at: 0)
    }
    return data
  }
  static func markdown(_ data: ListData) -> Data {
    var text = "# ToDo List\n"
    for done in [false, true] {
      text += done ? "\n## 已完成\n" : "\n## 待办\n"
      for item in data.items where item.done == done {
        text += "\n- [\(done ? "x" : " ")] \(item.title)"
        if item.manualRush == true { text += " 🔴" }
        if let due = item.due { text += " · " + due.formatted(date: .numeric, time: .shortened) }
        text += "\n"
        if !item.note.isEmpty {
          text += "  " + item.note.replacingOccurrences(of: "\n", with: "\n  ") + "\n"
        }
      }
    }
    return Data(text.utf8)
  }
  static func read(_ url: URL) throws -> ListData {
    let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
    let raw = bytes.starts(with: [31, 139]) ? try Codec.gzip(bytes, decompress: true) : bytes
    if url.lastPathComponent.hasSuffix(".json.gz"),
      url.lastPathComponent.split(separator: "-").count == 4,
      !url.lastPathComponent.hasSuffix("-" + Codec.hash(raw) + ".json.gz")
    {
      throw VaultError.damaged
    }
    return Codec.normalized(try Codec.decode(raw))
  }
}
extension ListData {
  var summary: String {
    "待办 \(items.filter{!$0.done}.count)  ·  已完成 \(items.filter{$0.done}.count)  ·  最近删除 \(trash.count)"
  }
}
extension ArchiveEntry {
  var name: String {
    let kindName = ["daily": "每日备份", "snapshots": "历史快照", "upgrades": "升级前备份"][kind] ?? kind
    return kindName + "  " + timestamp.formatted(date: .numeric, time: .standard)
  }
}
