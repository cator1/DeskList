import CryptoKit
import Foundation
import zlib

enum VaultError: String, LocalizedError {
  case damaged = "文件校验失败，已停止覆盖。"
  case newer = "数据版本不兼容，请使用对应版本的 DeskList。"
  case missing = "找不到主数据，请先检查本地备份。"
  case changed = "数据文件已在外部更改，已停止写入。"
  case busy = "DeskList 正在运行，请先正常退出再进行恢复。"
  case invalid = "操作参数无效，或没有找到对应的备份或任务。"
  case tooLarge = "文件超出本工具的安全解压上限。"
  var errorDescription: String? { rawValue }
}
enum Codec {
  static let limit = 512 * 1024 * 1024
  static func hash(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }
  static func encode(_ data: ListData) throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let bytes = try encoder.encode(data)
    _ = try decode(bytes)
    return bytes
  }
  // Check the envelope before decoding tasks, including for future file versions.
  // Reusing the decoder avoids a second JSON tree for the whole archive.
  private struct Document: Decodable {
    enum Key: String, CodingKey { case schemaVersion, deletedItems }
    let list: ListData
    init(from decoder: Decoder) throws {
      let fields = try decoder.container(keyedBy: Key.self)
      if fields.contains(.schemaVersion) {
        guard (try? fields.decode(Int.self, forKey: .schemaVersion)) == 2 else {
          throw VaultError.newer
        }
        guard fields.contains(.deletedItems), try !fields.decodeNil(forKey: .deletedItems) else {
          throw VaultError.damaged
        }
      } else if fields.contains(.deletedItems) {
        throw VaultError.damaged
      }
      list = try ListData(from: decoder)
    }
  }

  static func decode(_ bytes: Data) throws -> ListData {
    guard bytes.count <= limit else { throw VaultError.tooLarge }
    let list = try JSONDecoder().decode(Document.self, from: bytes).list
    var ids = Set<UUID>()
    func valid(_ d: Date?) -> Bool {
      guard let d else { return true }
      return d >= Date.distantPast && d <= Date.distantFuture
    }
    guard valid(list.draftDue), list.trash.allSatisfy({ valid($0.deletedAt) && $0.position >= 0 })
    else { throw VaultError.damaged }
    func validate(_ item: Item) throws {
      guard ids.insert(item.id).inserted, valid(item.created), valid(item.due) else {
        throw VaultError.damaged
      }
    }
    for item in list.items { try validate(item) }
    for entry in list.trash { try validate(entry.item) }
    return list
  }
  static func normalized(_ input: ListData) -> ListData {
    var data = input
    data.schemaVersion = 2
    data.deletedItems = input.trash
    return data
  }
  static func gzip(_ bytes: Data, decompress: Bool = false) throws -> Data {
    guard !bytes.isEmpty, bytes.count <= limit else { throw VaultError.damaged }
    var stream = z_stream()
    let size = Int32(MemoryLayout<z_stream>.size)
    let result =
      decompress
      ? inflateInit2_(&stream, 31, ZLIB_VERSION, size)
      : deflateInit2_(&stream, 6, Z_DEFLATED, 31, 8, Z_DEFAULT_STRATEGY, ZLIB_VERSION, size)
    guard result == Z_OK else { throw VaultError.damaged }
    defer { if decompress { inflateEnd(&stream) } else { deflateEnd(&stream) } }
    return try bytes.withUnsafeBytes { raw -> Data in
      stream.next_in = UnsafeMutablePointer(mutating: raw.bindMemory(to: Bytef.self).baseAddress)
      stream.avail_in = uInt(bytes.count)
      var output = Data()
      var buffer = [UInt8](repeating: 0, count: 65536)
      while true {
        let status = buffer.withUnsafeMutableBufferPointer { buf -> Int32 in
          stream.next_out = buf.baseAddress
          stream.avail_out = uInt(buf.count)
          return decompress ? inflate(&stream, Z_NO_FLUSH) : deflate(&stream, Z_FINISH)
        }
        guard status == Z_OK || status == Z_STREAM_END else { throw VaultError.damaged }
        let count = buffer.count - Int(stream.avail_out)
        guard output.count + count <= limit else { throw VaultError.tooLarge }
        output.append(contentsOf: buffer.prefix(count))
        if status == Z_STREAM_END {
          guard stream.avail_in == 0 else { throw VaultError.damaged }
          return output
        }
      }
    }
  }
}

struct ArchiveEntry: Codable {
  let kind: String
  let file: String
  let day: String
  let timestamp: Date
  let checksum: String
  let bytes: Int
  let count: Int
  let version: Int
}
final class Archives {
  let root: URL
  let fm = FileManager.default
  var budget = 100 * 1024 * 1024
  var entries: [ArchiveEntry] = []
  var invalid: [String] = []
  var index: URL { root.appending(path: "backup-index.json") }
  static let kinds = ["daily", "snapshots", "upgrades"]
  init(_ root: URL) { self.root = root }
  static func day(_ now: Date) -> String {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    let parts = calendar.dateComponents([.year, .month, .day], from: now)
    return String(format: "%04d%02d%02d", parts.year!, parts.month!, parts.day!)
  }
  func directory(_ kind: String) -> URL { root.appending(path: "backups").appending(path: kind) }
  func location(_ entry: ArchiveEntry) -> URL { directory(entry.kind).appending(path: entry.file) }
  static func mkdir(_ url: URL) throws {
    try FileManager.default.createDirectory(
      at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true else {
      throw VaultError.invalid
    }
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: url.path)
  }
  static func write(_ data: Data, to url: URL) throws {
    try data.write(to: url, options: .atomic)
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    guard try Data(contentsOf: url) == data else { throw VaultError.damaged }
  }
  func read(_ url: URL) throws -> Data {
    let packed = try Data(contentsOf: url, options: .mappedIfSafe)
    let content = try Codec.gzip(packed, decompress: true)
    guard url.lastPathComponent.hasSuffix("-" + Codec.hash(content) + ".json.gz") else {
      throw VaultError.damaged
    }
    _ = try Codec.decode(content)
    return content
  }
  // The file names and gzip contents are authoritative; the index is disposable.
  func scan() throws {
    var found = [ArchiveEntry]()
    invalid = []
    for kind in Self.kinds {
      let dir = directory(kind)
      guard fm.fileExists(atPath: dir.path) else { continue }
      for url in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
      where url.lastPathComponent.hasSuffix(".json.gz") {
        let name = url.lastPathComponent
        let parts = name.split(separator: "-")
        guard parts.count == 4, let t = Double(parts[1]), t.isFinite, t > 0,
          let raw = try? read(url), let list = try? Codec.decode(raw),
          let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        else {
          invalid.append(name)
          continue
        }
        found.append(
          ArchiveEntry(
            kind: kind, file: name, day: String(parts[0]),
            timestamp: Date(timeIntervalSince1970: t / 1_000_000), checksum: Codec.hash(raw),
            bytes: size, count: list.items.count, version: list.schemaVersion ?? 1))
      }
    }
    entries = found.sorted { $0.timestamp > $1.timestamp }
  }
  func saveIndex() throws {
    let enc = JSONEncoder()
    enc.outputFormatting = [.sortedKeys]
    let data = try enc.encode(entries)
    if (try? Data(contentsOf: index)) != data { try Self.write(data, to: index) }
  }
  @discardableResult func capture(_ raw: Data, kind: String, now: Date) throws -> ArchiveEntry {
    let list = try Codec.decode(raw)
    let hash = Codec.hash(raw)
    if let latest = entries.first(where: { $0.kind == kind }), latest.checksum == hash,
      kind != "daily" || latest.day == Self.day(now), (try? read(location(latest))) == raw
    {
      return latest
    }
    let folder = directory(kind)
    try Self.mkdir(folder)
    let day = Self.day(now)
    let name =
      "\(day)-\(Int64(now.timeIntervalSince1970*1_000_000))-\(UUID().uuidString.prefix(8))-\(hash).json.gz"
    let url = folder.appending(path: name)
    let same = entries.first { $0.checksum == hash && (try? read(location($0))) == raw }
    if let same, (try? fm.linkItem(at: location(same), to: url)) != nil {
      // Identical daily and snapshot contents share immutable storage.
    } else {
      try Self.write(Codec.gzip(raw), to: url)
    }
    guard try read(url) == raw else { throw VaultError.damaged }
    let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
    let entry = ArchiveEntry(
      kind: kind, file: name, day: day, timestamp: now, checksum: hash, bytes: size,
      count: list.items.count, version: list.schemaVersion ?? 1)
    entries.insert(entry, at: 0)
    return entry
  }
  func prune(_ now: Date) throws {
    let oldest = Self.day(Calendar.current.date(byAdding: .day, value: -6, to: now)!)
    var snapshots = 0
    var days = Set<String>()
    var keep = [ArchiveEntry]()
    var remove = [ArchiveEntry]()
    for e in entries {
      if e.kind == "snapshots" { snapshots += 1 }
      let outdated =
        e.kind == "daily" && (e.day < oldest || !days.insert(e.day).inserted || days.count > 7)
      if (outdated || (e.kind == "snapshots" && snapshots > 5)) && !keep.isEmpty {
        remove.append(e)
      } else {
        keep.append(e)
      }
    }
    func usage() -> Int {
      var hashes = Set<String>()
      return keep.reduce(0) { $0 + (hashes.insert($1.checksum).inserted ? $1.bytes : 0) }
    }
    let newest = keep.first?.file
    for kind in ["snapshots", "daily"] {
      for e in keep.reversed() where e.kind == kind && e.file != newest && usage() > budget {
        remove.append(e)
        keep.removeAll { $0.file == e.file }
      }
    }
    if !remove.isEmpty {
      guard let entry = keep.first, (try? read(location(entry))) != nil else {
        throw VaultError.damaged
      }
      for e in remove { try fm.removeItem(at: location(e)) }
    }
    entries = keep
    try saveIndex()
  }
}
