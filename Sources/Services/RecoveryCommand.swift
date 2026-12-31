import Foundation

// Read-only by default. Offline writes require the exact preflight fingerprint and the app lock.
enum RecoveryCommand {
  static func run(_ arguments: [String], root: URL) throws {
    let file = root.appending(path: "tasks.json")
    let vault = Vault(file)
    if arguments == ["list"] {
      try vault.archives.scan()
      for e in vault.archives.entries { print(e.name, e.count, e.file) }
      print("无法验证", vault.archives.invalid.count)
      return
    }
    guard arguments.count >= 2, ["preview", "restore"].contains(arguments[0]) else {
      throw VaultError.invalid
    }
    let apply = arguments[0] == "restore"
    if apply { try vault.acquire() }
    try vault.archives.scan()
    guard let e = vault.archives.entries.first(where: { $0.file == arguments[1] }) else {
      throw VaultError.invalid
    }
    let incoming = try vault.readEntry(e)
    let exists = FileManager.default.fileExists(atPath: file.path)
    let before = exists ? try Data(contentsOf: file) : Data()
    let token = exists ? Codec.hash(before) : "missing"
    if !apply {
      print("当前文件指纹", token)
      print(e.name, incoming.summary)
      if arguments.dropFirst(2).first == "--items" {
        for task in incoming.items + incoming.trash.map({ $0.item }) {
          print(task.id.uuidString, task.title.debugDescription)
        }
      }
      return
    }
    guard [4, 6].contains(arguments.count), arguments[2] == "--expected", arguments[3] == token
    else { throw VaultError.changed }
    var current: ListData?
    do { current = try vault.load(prune: false) } catch { if !vault.damaged { throw error } }
    let merged: ListData
    if arguments.count == 6 {
      guard let current, ["copy", "replace"].contains(arguments[4]),
        let id = UUID(uuidString: arguments[5]),
        let task = (incoming.items + incoming.trash.map({ $0.item })).first(where: { $0.id == id })
      else { throw VaultError.invalid }
      merged = Recovery.merge(task, into: current, copy: arguments[4] == "copy")
    } else {
      merged = incoming
    }
    print(try vault.restore(merged).summary)
  }
}
