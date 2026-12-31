import Darwin
import Foundation

final class Vault {
  let file: URL
  let archives: Archives
  private let fm = FileManager.default
  private var last: Data?
  private var descriptor: Int32 = -1
  private(set) var damaged = false
  private var lastDay = ""
  var root: URL { file.deletingLastPathComponent() }
  var marker: URL { root.appending(path: ".initialized") }
  init(_ url: URL) {
    file = url
    archives = Archives(url.deletingLastPathComponent())
  }
  deinit { if descriptor >= 0 { close(descriptor) } }
  func acquire() throws {
    if descriptor >= 0 { return }
    try Archives.mkdir(root)
    let fd = Darwin.open(root.appending(path: ".lock").path, O_RDWR | O_CREAT | O_NOFOLLOW, 0o600)
    guard fd >= 0 else { throw VaultError.invalid }
    guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
      close(fd)
      throw VaultError.busy
    }
    descriptor = fd
  }
  private func preserve(_ raw: Data) throws {
    let dir = root.appending(path: "recovery")
    try Archives.mkdir(dir)
    let path = dir.appending(path: Codec.hash(raw) + ".original")
    if !fm.fileExists(atPath: path.path) { try Archives.write(raw, to: path) }
  }
  // All callers pass bytes round-trip validated by Codec.encode.
  private func writeValidated(_ raw: Data) throws {
    if let last {
      guard (try? Data(contentsOf: file)) == last else { throw VaultError.changed }
    } else if fm.fileExists(atPath: file.path) {
      throw VaultError.changed
    }
    try Archives.write(raw, to: file)
    last = raw
    if !fm.fileExists(atPath: marker.path) { try Archives.write(Data("2".utf8), to: marker) }
  }
  func load(now: Date = .now, prune: Bool = true) throws -> ListData {
    try acquire()
    try archives.scan()
    if !fm.fileExists(atPath: file.path) {
      guard !fm.fileExists(atPath: marker.path), !fm.fileExists(atPath: archives.index.path),
        archives.entries.isEmpty, archives.invalid.isEmpty
      else {
        damaged = true
        throw VaultError.missing
      }
      let initial = ListData()
      try writeValidated(Codec.encode(initial))
      return initial
    }
    guard try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
      throw VaultError.invalid
    }
    let raw = try Data(contentsOf: file)
    last = raw
    let old: ListData
    do { old = try Codec.decode(raw) } catch VaultError.newer { throw VaultError.newer } catch {
      try preserve(raw)
      damaged = true
      throw VaultError.damaged
    }
    var data = Codec.normalized(old)
    if old.schemaVersion == nil {
      try archives.capture(raw, kind: "upgrades", now: now)
      try archives.capture(raw, kind: "daily", now: now)
      try archives.saveIndex()
      try writeValidated(Codec.encode(data))
    }
    if !fm.fileExists(atPath: marker.path) { try Archives.write(Data("2".utf8), to: marker) }
    try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    if prune { data.expire(now) }
    if data.trash.count != old.trash.count { try commit(data, now: now) }
    if prune { try archives.prune(now) }
    lastDay = Archives.day(now)
    return data
  }
  func commit(_ data: ListData, now: Date = .now, important: Bool = false) throws {
    guard descriptor >= 0, !damaged, let raw = last else { throw VaultError.damaged }
    guard (try? Data(contentsOf: file)) == raw else { throw VaultError.changed }
    let encoded = try Codec.encode(data)
    guard encoded != raw else { return }
    let day = Archives.day(now)
    if important { try archives.scan() }
    let latest = archives.entries.first { $0.kind == "snapshots" }
    let daily = archives.entries.first { $0.kind == "daily" && $0.day == day }
    let snapshot = important || latest == nil || now.timeIntervalSince(latest!.timestamp) >= 1800
    if daily == nil || snapshot {
      if daily == nil { try archives.capture(raw, kind: "daily", now: now) }
      if snapshot { try archives.capture(raw, kind: "snapshots", now: now) }
      try archives.prune(now)
    }
    try writeValidated(encoded)
    lastDay = day
  }
  func maintain(_ now: Date) throws {
    if lastDay != Archives.day(now) {
      try archives.scan()
      try archives.prune(now)
      lastDay = Archives.day(now)
    }
  }
  func backup(now: Date = .now) throws {
    guard let raw = last, !damaged, try Data(contentsOf: file) == raw else {
      throw VaultError.changed
    }
    try archives.capture(raw, kind: "snapshots", now: now)
    try archives.prune(now)
  }
  func readEntry(_ e: ArchiveEntry) throws -> ListData {
    let raw = try archives.read(archives.location(e))
    guard Codec.hash(raw) == e.checksum else { throw VaultError.damaged }
    return Codec.normalized(try Codec.decode(raw))
  }
  func restore(_ incoming: ListData, now: Date = .now) throws -> ListData {
    var next = Codec.normalized(incoming)
    next.expire(now)
    if damaged {
      let bytes = try Codec.encode(next)
      if let last { try preserve(last) }
      try writeValidated(bytes)
      damaged = false
    } else {
      try commit(next, now: now, important: true)
    }
    return next
  }
}
