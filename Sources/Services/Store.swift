import AppKit
import SwiftUI

final class Store: ObservableObject {
  let url: URL
  @Published var error = ""
  @Published var locked = false
  @Published var now = Date()
  var onChange: (() -> Void)?
  private var editing = false
  private var applying = false
  private var important = false
  private var disk: Vault?
  let queue = DispatchQueue(label: "DeskList.local.storage", qos: .utility)
  private var failure: String = ""
  private var sequence = 0
  var root: URL { url.deletingLastPathComponent() }
  private var cleanupDay = ""
  private var pending: DispatchWorkItem?
  private(set) var writeCount = 0
  private var cachedIndex: TaskIndex?
  func taskIndex(at instant: Date? = nil, fading: Set<UUID> = []) -> TaskIndex {
    let limits = Urgency.Cutoffs(instant ?? now)
    if !fading.isEmpty { return TaskIndex(data.items, limits: limits, fading: fading) }
    if let cachedIndex, cachedIndex.limits == limits { return cachedIndex }
    let index = TaskIndex(data.items, limits: limits)
    cachedIndex = index
    return index
  }

  @Published var data = ListData() {
    didSet {
      if !editing { cachedIndex = nil }
      guard !applying else { return }
      if editing {
        deferWrite()
      } else {
        save()
        onChange?()
      }
    }
  }

  // Only edit text here. Structural mutations must invalidate the index and queue a save.
  func editText(_ change: (inout ListData) -> Void) {
    editing = true
    defer { editing = false }
    change(&data)
  }
  private func deferWrite() {
    pending?.cancel()
    let job = DispatchWorkItem { [weak self] in self?.flush() }
    pending = job
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: job)
  }
  func flush() {
    guard !locked else { return }
    if pending != nil || !error.isEmpty { save() }
    if disk != nil {
      let result = queue.sync { failure }
      if error != result { error = result }
    }
  }
  init(_ url: URL, managed: Bool = false) {
    self.url = url
    do {
      if managed {
        let vault = Vault(url)
        disk = vault
        data = try queue.sync { try vault.load() }
        cleanupDay = Archives.day(.now)
      } else if FileManager.default.fileExists(atPath: url.path) {
        data = try Codec.decode(Data(contentsOf: url))
      }
    } catch {
      locked = true
      self.error = "读取失败，已保护原文件 · " + error.localizedDescription
    }
  }
  func save() {
    pending?.cancel()
    pending = nil
    guard !locked else { return }
    let captured = data
    let forced = important
    important = false
    writeCount += 1
    if let disk {
      sequence += 1
      let revision = sequence
      let time = Date()
      queue.async { [self] in
        do {
          try disk.commit(captured, now: time, important: forced || !failure.isEmpty)
          failure = ""
        } catch { failure = "未保存 · " + error.localizedDescription }
        let message = failure
        DispatchQueue.main.async { [weak self] in
          if let self, self.sequence == revision, self.error != message { self.error = message }
        }
      }
      return
    }
    do {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Codec.encode(data).write(to: url, options: .atomic)
      error = ""
    } catch { self.error = error.localizedDescription }
  }
  func maintain(_ now: Date) {
    guard !locked, let disk else { return }
    let day = Archives.day(now)
    guard day != cleanupDay else { return }
    cleanupDay = day
    if data.trash.contains(where: { $0.expiry <= now }) {
      DispatchQueue.main.async { [weak self] in self?.data.expire(now) }
    }
    queue.async {
      do { try disk.maintain(now) } catch {
        DispatchQueue.main.async { self.error = "备份清理失败 · " + error.localizedDescription }
      }
    }
  }
  func discard(_ id: UUID) {
    flush()
    guard !locked, error.isEmpty else { return }
    important = true
    data.discard(id, at: .now)
  }
  func clearTrash() {
    flush()
    guard !locked, error.isEmpty else { return }
    important = true
    data.trash = []
  }
  func recover(_ id: UUID?) {
    guard !locked else { return }
    data.recover(id, at: .now)
  }
  func access<T>(_ operation: (Vault) throws -> T) throws -> T {
    flush()
    guard let disk, (!locked && error.isEmpty) || disk.damaged else { throw VaultError.invalid }
    return try queue.sync { try operation(disk) }
  }
  func replace(_ proposed: ListData) throws {
    let list = try access { try $0.restore(proposed) }
    applying = true
    data = list
    applying = false
    locked = false
    error = ""
    onChange?()
  }
  @discardableResult func move(_ id: UUID, onto target: UUID, at now: Date) -> Bool {
    guard id != target else { return false }
    for (level, var list) in Urgency.groups(data.items, at: now) {
      guard let from = list.firstIndex(where: { $0.id == id }),
        let to = list.firstIndex(where: { $0.id == target })
      else { continue }
      let moving = list.remove(at: from)
      list.insert(moving, at: to)
      let order = Dictionary(
        uniqueKeysWithValues: list.enumerated().map { ($0.element.id, $0.offset) })
      var next = data
      for i in next.items.indices {
        if let n = order[next.items[i].id] {
          next.items[i].rank = n
          next.items[i].rankedGroup = level.rawValue
        } else if next.items[i].rankedGroup == level.rawValue {
          next.items[i].rank = nil
          next.items[i].rankedGroup = nil
        }
      }
      data = next
      return true
    }
    return false
  }
  func resetOrder() {
    var next = data
    for i in next.items.indices {
      next.items[i].rank = nil
      next.items[i].rankedGroup = nil
    }
    data = next
  }
  func add() {
    let title = data.draft.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else { return }
    var next = data
    next.items.insert(
      Item(
        title: title, note: next.draftNote ?? "", due: next.draftDue, manualRush: next.draftRush),
      at: 0)
    next.draft = ""
    next.draftDue = nil
    next.draftRush = nil
    next.draftNote = nil
    data = next
  }
}
