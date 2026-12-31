import AppKit
import SwiftUI

let scratch = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
defer { try? FileManager.default.removeItem(at: scratch) }
let path = scratch.appending(path: "\(UUID()).json")
let s = Store(path)
s.data.draft = "   "
s.add()
precondition(s.data.items.isEmpty)
s.data.draft = " 测试任务 "
s.add()
s.data.items[0].note = "第一行\n第二行"
s.data.items[0].done = true
s.data.draft = "草稿"
let t = Store(path)
precondition(
  t.data.draft == "草稿" && t.data.items.first?.title == "测试任务" && t.data.items[0].done
    && t.data.items[0].note == "第一行\n第二行")
t.data.items[0].done = false
precondition(!Store(path).data.items[0].done)
let due = Date(timeIntervalSince1970: 1_800_000_000)
t.data.draftDue = due
t.data.draftNote = "多行\n详情"
let draft = Store(path)
draft.add()
let saved = Store(path).data
precondition(
  saved.items.count == 2 && saved.items[0].title == "草稿" && saved.items[0].due == due
    && saved.items[0].note == "多行\n详情")
precondition(
  saved.items[1].due == nil && saved.draftDue == nil && saved.draftNote == nil
    && saved.draft.isEmpty)
let legacy = try JSONDecoder().decode(
  ListData.self, from: Data(#"{"items":[],"draft":"old","showDone":false}"#.utf8))
precondition(legacy.draftRush == nil)
draft.data.draft = "manual"
draft.data.draftRush = true
let restored = Store(path)
restored.add()
let red = Store(path).data
precondition(red.draftRush == nil && red.items.first?.manualRush == true)
// Undo consecutive deletions individually, preserving order and completion state.
do {
  let testStore = Store(scratch.appending(path: "undo.json"))
  let first = Item(title: "first", manualRush: true)
  var second = Item(title: "second")
  second.done = true
  testStore.data.items = [first, second]
  testStore.discard(first.id)
  testStore.discard(second.id)
  testStore.recover(second.id)
  precondition(
    testStore.data.items.first?.done == true && testStore.data.trash.first?.id == first.id)
  testStore.recover(first.id)
  precondition(testStore.data.items.map(\.id) == [first.id, second.id])
  precondition(testStore.data.items.first?.manualRush == true && testStore.data.trash.isEmpty)
}
try Data("bad".utf8).write(to: path)
let u = Store(path)
precondition(u.locked)
var hover = Hover()
func tick(_ time: Double, _ folded: Bool, _ tab: Bool, _ card: Bool, _ protect: Bool = false)
  -> Bool?
{
  hover.update(now: time, folded: folded, onTab: tab, onCard: card, protected: protect)
}
precondition(tick(0, true, true, false) == false)
precondition(tick(0.08, true, false, false) == nil)
precondition(tick(1, true, true, false, true) == nil)
precondition(tick(1.16, true, true, false) == false)
hover = Hover()
precondition(tick(3, false, true, false) == nil)
precondition(tick(4, false, false, false) == nil)
precondition(tick(4.30, false, false, false) == nil)
precondition(tick(4.32, false, false, true) == nil)
precondition(tick(5, false, false, false) == nil)
precondition(tick(5.1, false, false, true) == nil)
precondition(tick(6, false, false, false, true) == nil)
precondition(tick(7, false, false, false) == nil)
precondition(tick(11.99, false, false, false) == nil)
precondition(tick(12, false, false, false) == true)
hover = Hover()
precondition(tick(20, false, false, true) == nil)
precondition(tick(21, false, false, false) == nil)
precondition(tick(25, false, false, true) == nil)
precondition(tick(31, false, false, false) == nil)
precondition(tick(35.99, false, false, false) == nil)
precondition(tick(36, false, false, false) == true)
let calendar = Calendar.current
let today = calendar.startOfDay(
  for: calendar.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 12))!)
func day(_ n: Int) -> Date { calendar.date(byAdding: .day, value: n, to: today)! }
let now = today.addingTimeInterval(20 * 3600)
for time in [today, now, day(1).addingTimeInterval(-1)] {
  let cases: [(Date, Urgency)] = [
    (day(-1), .urgent), (time, .urgent), (day(2).addingTimeInterval(-0.01), .urgent),
    (day(2), .soon), (day(8).addingTimeInterval(-0.01), .soon), (day(8), .later),
  ]
  for (due, expected) in cases { precondition(Urgency.classify(due, at: time) == expected) }
}
let pending = [
  Item(title: "none"), Item(title: "later", due: day(8)), Item(title: "done", due: now, done: true),
]
precondition(!Urgency.hasRush(pending, at: now))
precondition(Urgency.hasRush([Item(title: "late", due: day(-1))], at: now))
precondition(
  Urgency.hasRush([Item(title: "tomorrow", due: day(2).addingTimeInterval(-1))], at: now))
precondition(!Urgency.hasRush([Item(title: "later", due: day(2))], at: now))
hover = Hover()
precondition(tick(0, false, false, false, true) == nil)
precondition(tick(20, false, false, false, true) == nil)
precondition(tick(21, false, false, false) == nil)
precondition(tick(26, false, false, false) == true)
let groups = Urgency.groups(pending, at: now)
precondition(groups[.later]?.map { $0.title } == ["later", "none"] && groups[.urgent] == nil)
precondition(Urgency.groups(pending, at: day(1))[.soon]?.count == 1)
let mixed = Urgency.groups(
  pending + [Item(title: "soon", due: day(2)), Item(title: "urgent", due: now)], at: now)
print(Urgency.allCases.map { $0.range(at: now) })
precondition(
  Urgency.visible(mixed, selection: nil).map { $0.title } == ["urgent", "soon", "later", "none"])
precondition(Urgency.visible(mixed, selection: .soon).map { $0.title } == ["soon"])
precondition(Urgency.visible(groups, selection: .urgent).isEmpty)
var testItems = [
  Item(title: "no date", manualRush: true), Item(title: "far", due: day(30), manualRush: true),
]
precondition(
  Urgency.groups(testItems, at: now)[.urgent]?.count == 2 && Urgency.hasRush(testItems, at: now))
testItems[0].done = true
testItems[1].manualRush = nil
precondition(
  !Urgency.hasRush(testItems, at: now) && Urgency.groups(testItems, at: now)[.later]?.count == 1)
testItems[1].due = day(1)
precondition(Urgency.hasRush(testItems, at: now))
let sample = Store(scratch.appending(path: UUID().uuidString + ".json"))
let a = Item(title: "A", due: now)
let b = Item(title: "B", due: day(1))
let c = Item(title: "C", due: day(3))
sample.data.items = [a, b, c]
precondition(!sample.move(a.id, onto: c.id, at: now))
precondition(sample.move(b.id, onto: a.id, at: now))
precondition(Urgency.groups(Store(sample.url).data.items, at: now)[.urgent]?.first?.id == b.id)
sample.resetOrder()
precondition(Urgency.groups(sample.data.items, at: now)[.urgent]?.first?.id == a.id)
precondition(DueText.label(day(1), now: now).hasPrefix("明天"))
precondition(DueText.label(now.addingTimeInterval(3600), now: now).contains("剩余 1 小时"))
precondition(DueText.label(day(-1), now: now).contains("已逾期"))
precondition(
  References.urls(
    "文档 https://example.org/paper.pdf\n~/Documents/Some File.pdf\n/Applications\nfile:///tmp/a.txt"
  ).count == 4)
precondition(TabSignal([a, b, c], now: now).rush == 2 && TabSignal([c], now: now).working)
precondition(TabSignal([a], now: now.addingTimeInterval(60)).overdue)
let frames = [
  a.id: CGRect(x: 0, y: 0, width: 300, height: 44),
  b.id: CGRect(x: 0, y: 44, width: 300, height: 68),
  c.id: CGRect(x: 0, y: 112, width: 300, height: 40),
]
var moving = LiveMove(a.id, group: [a, b], frames: frames, scroll: 0)!
moving.translation = 30
moving.update(scroll: 0)
precondition(moving.displacement(a.id) == 30 && moving.displacement(b.id) == 0)
moving.update(scroll: 6)
precondition(moving.target == b.id && moving.displacement(b.id) == -44)
moving.translation = 500
moving.update(scroll: 0)
precondition(moving.offset == 68 && moving.displacement(c.id) == 0)
moving.translation = 0
moving.update(scroll: 0)
precondition(moving.target == a.id)
var reverse = LiveMove(c.id, group: [a, b, c], frames: frames, scroll: 0)!
reverse.translation = -100
reverse.update(scroll: 0)
precondition(reverse.target == a.id && reverse.displacement(b.id) == 40)
let typed = Store(scratch.appending(path: "text.json"))
for i in 1...100 { typed.editText { $0.draft = String(i) } }
precondition(typed.writeCount == 0)
RunLoop.main.run(until: Date().addingTimeInterval(0.55))
precondition(typed.writeCount == 1 && Store(typed.url).data.draft == "100")
typed.editText { $0.draft = "flush" }
typed.flush()
precondition(Store(typed.url).data.draft == "flush")
typed.editText { $0.draft = "commit" }
typed.add()
precondition(Store(typed.url).data.items.first?.title == "commit")
let minute = Calendar.current.dateInterval(of: .minute, for: now)!.end
precondition(RefreshPlan.next(now: now, folded: false, dates: [day(2)]) == day(1))
let laterToday = now.addingTimeInterval(7200)
precondition(RefreshPlan.next(now: now, folded: false, dates: [laterToday]) == minute)
precondition(
  RefreshPlan.next(now: now, folded: false, dates: [laterToday], visible: false)
    == laterToday.addingTimeInterval(0.1))
for (offset, wait): (Double, Double) in [
  (125, 5), (60, 60.1), (0, 0.1), (-1, 59), (-59, 1), (-60, 60), (-3599, 1),
  (-3600, 3600), (-7201, 3599), (-86399, 1), (-172799, 1),
] {
  let due = now.addingTimeInterval(offset)
  let next = RefreshPlan.next(now: now, folded: false, dates: [due, day(4)])
  precondition(abs(next.timeIntervalSince(now) - wait) < 0.001)
  precondition(DueText.label(due, now: now) != DueText.label(due, now: next))
}
precondition(RefreshPlan.next(now: now, folded: false, dates: [day(-3)]) == day(1))
precondition(RefreshPlan.next(now: now, folded: true, dates: [day(-1)]) == day(1))
do {
  var cal = Calendar(identifier: .gregorian)
  cal.timeZone = TimeZone(identifier: "America/Los_Angeles")!
  let start = cal.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 22))!
  let change = RefreshPlan.next(now: start, folded: true, dates: [], calendar: cal)
  precondition(change == start.addingTimeInterval(3600))
  precondition(Urgency.Cutoffs(change, calendar: cal) != Urgency.Cutoffs(start, calendar: cal))
}
do {
  let indexed = Store(scratch.appending(path: "indexed.json"))
  indexed.now = now
  indexed.data.items = [a, b, c]
  precondition(indexed.taskIndex().counts[.urgent] == 2)
  indexed.editText { $0.items[0].title = "edited" }
  let row = indexed.taskIndex().groups[.urgent]!.first!
  precondition(indexed.data.items[row.offset].title == "edited")
  indexed.data.items[0].done = true
  let transient = indexed.taskIndex(fading: [a.id])
  precondition(transient.groups[.urgent]?.count == 2 && transient.counts[.urgent] == 1)
  precondition(transient.completed.isEmpty && transient.finished == 1)
  precondition(indexed.taskIndex().completed.first?.id == a.id)
  indexed.now = day(2)
  precondition(indexed.taskIndex().counts[.urgent] == 2)
  indexed.data.items[2].due = nil
  precondition(indexed.taskIndex().dates == [b.due!])
  indexed.data.items[2].manualRush = true
  precondition(indexed.taskIndex().counts[.urgent] == 2)
  for time in [now, day(1), day(2)] {
    for due in [day(-4), now.addingTimeInterval(-3666), now, day(1), day(2), day(8)] {
      for done in [true, false] {
        let ref = RowClock(time).displayTime(for: Item(title: "row", due: due, done: done))
        precondition(
          DueText.label(due, now: ref, done: done) == DueText.label(due, now: time, done: done))
      }
    }
  }
}
print("PASS refresh schedule, occlusion, DST, task index, row dates")
precondition(RefreshPlan.next(now: now, folded: true, dates: []) == day(1))
let deadline = now.addingTimeInterval(3)
precondition(
  RefreshPlan.next(now: now, folded: true, dates: [deadline]) == deadline.addingTimeInterval(0.1))
print("PASS")

func verifyProtection() throws {
  func rejected(_ operation: () throws -> Void) {
    do {
      try operation()
      fatalError("Expected a rejection")
    } catch {}
  }
  let base = scratch.appending(path: "vault")
  try Archives.mkdir(base)
  let file = base.appending(path: "tasks.json")
  for prefix in [
    #""schemaVersion":2,"#, #""schemaVersion":2,"deletedItems":null,"#,
    #""deletedItems":[],"#, #""schemaVersion":2,"deletedItems":{},"#,
  ] {
    let bytes = Data(("{" + prefix + #""items":[],"draft":"","showDone":false}"#).utf8)
    rejected { _ = try Codec.decode(bytes) }
  }
  do {
    _ = try Codec.decode(Data(#"{"schemaVersion":3}"#.utf8))
    fatalError("Future version accepted")
  } catch VaultError.newer {}
  let initial = Item(title: "sample", note: "notes", manualRush: true, rank: 4, rankedGroup: "Rush")
  var oldList = ListData(items: [initial], draft: "draft")
  oldList.schemaVersion = nil
  oldList.deletedItems = nil
  let original = try JSONEncoder().encode(oldList)
  try original.write(to: file)
  let day0 = Date(timeIntervalSince1970: 1_767_276_000)
  func later(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: n, to: day0)! }
  let raw = Data(repeating: 32, count: 220000)
  let compressed = try Codec.gzip(raw)
  let roundTrip = try Codec.gzip(compressed, decompress: true)
  precondition(raw == roundTrip)
  rejected { _ = try Codec.gzip(Data(compressed.dropLast()), decompress: true) }
  rejected { _ = try Codec.gzip(Data("bad".utf8), decompress: true) }
  var list = ListData()
  do {
    let v = Vault(file)
    list = try v.load(now: day0)
    precondition(list.schemaVersion == 2 && list.draft == "draft" && list.items[0].id == initial.id)
    let archive = v.archives
    let upgrade = archive.entries.first { $0.kind == "upgrades" }!
    let backed = try archive.read(archive.location(upgrade))
    precondition(original == backed)
    rejected { _ = try Vault(file).load() }
    list.discard(initial.id, at: day0)
    precondition(!Urgency.hasRush(list.items, at: day0) && list.trash.count == 1)
    try v.commit(list, now: day0, important: true)
    let count = archive.entries.count
    list.draft = "abc"
    try v.commit(list, now: day0.addingTimeInterval(100))
    precondition(archive.entries.count == count)
    list.recover(initial.id, at: later(29))
    precondition(list.trash.isEmpty && list.items[0].rank == 4 && list.items[0].manualRush == true)
    var expired = list
    expired.discard(initial.id, at: day0)
    expired.expire(later(30))
    precondition(expired.trash.isEmpty && expired.items.isEmpty)
    for d in 1...12 {
      list.draft = "day \(d)"
      try v.commit(list, now: later(d))
    }
    try archive.scan()
    precondition(archive.entries.filter { $0.kind == "snapshots" }.count == 5)
    precondition(archive.entries.filter { $0.kind == "daily" }.count == 7)
    let src = archive.entries.first { $0.kind == "daily" }!
    let prev = try v.readEntry(src)
    precondition(prev.draft == "day 11")
    let copy = Recovery.merge(initial, into: list, copy: true)
    precondition(copy.items.count == 2 && copy.items[1].id == initial.id)
    let restored = try v.restore(prev, now: later(12).addingTimeInterval(3))
    precondition(restored.draft == "day 11")
    let before = try v.readEntry(archive.entries.first { $0.kind == "snapshots" }!)
    precondition(before.draft == "day 12")
    let valid = try Data(contentsOf: file)
    var bad = list
    bad.items.append(initial)
    rejected { _ = try v.restore(bad) }
    bad = list
    bad.schemaVersion = 99
    rejected { _ = try Codec.decode(JSONEncoder().encode(bad)) }
    let after = try Data(contentsOf: file)
    precondition(after == valid)
    try Data("broken".utf8).write(to: archive.index)
    let damagedBackup = archive.entries.first { $0.kind == "daily" }!
    try Data("truncated".utf8).write(to: archive.location(damagedBackup), options: .atomic)
    try archive.scan()
    precondition(archive.invalid.count == 1)
    try archive.prune(later(12))
    let rebuilt = try JSONDecoder().decode(
      [ArchiveEntry].self, from: Data(contentsOf: archive.index))
    precondition(rebuilt.count == archive.entries.count)
    archive.budget = 1
    try archive.prune(later(12))
    precondition(archive.entries.count >= 1 && archive.entries.count <= 2)
    try Data("damaged".utf8).write(to: file)
    rejected { try v.commit(list) }
  }
  do {
    let w = Vault(file)
    rejected { _ = try w.load() }
    precondition(w.damaged)
    let bytes = try Data(contentsOf: file)
    precondition(bytes == Data("damaged".utf8))
    _ = try w.restore(list)
    try FileManager.default.removeItem(at: file)
  }
  do {
    let m = Vault(file)
    rejected { _ = try m.load() }
    precondition(!FileManager.default.fileExists(atPath: file.path))
    _ = try m.restore(list)
  }
  let ui = Store(file, managed: true)
  precondition(!ui.locked)
  ui.discard(initial.id)
  ui.flush()
  precondition(ui.data.items.isEmpty && ui.error.isEmpty)
  ui.recover(nil)
  ui.flush()
  let saved = try Codec.decode(Data(contentsOf: file))
  precondition(saved.items.first?.id == initial.id && saved.trash.isEmpty)
  print("PASS archive, deletion, recovery, migration, invalid files, retention, lock, budget")
}
try verifyProtection()
func verifyCommand() throws {
  let root = scratch.appending(path: "cli")
  let file = root.appending(path: "tasks.json")
  var name = ""
  do {
    let v = Vault(file)
    var data = try v.load()
    data.items = [Item(title: "one")]
    try v.commit(data)
    try v.backup()
    name = v.archives.entries.first!.file
    data.items.append(Item(title: "two"))
    try v.commit(data)
    do {
      try RecoveryCommand.run(["restore", name, "--expected", "bad"], root: root)
      fatalError()
    } catch VaultError.busy {}
  }
  let fingerprint = Codec.hash(try Data(contentsOf: file))
  do {
    try RecoveryCommand.run(["restore", name, "--expected", "bad"], root: root)
    fatalError()
  } catch VaultError.changed {}
  try RecoveryCommand.run(["restore", name, "--expected", fingerprint], root: root)
  let result = try Codec.decode(Data(contentsOf: file))
  precondition(result.items.count == 1)
  print("PASS offline recovery")
}
try verifyCommand()
