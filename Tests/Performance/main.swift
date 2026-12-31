import AppKit
import SwiftUI

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
defer { try? FileManager.default.removeItem(at: root) }
let now = Date()
// Offscreen SwiftUI layout, excluding process startup and display compositing.
func measure(_ n: Int, _ active: Int, _ show: Bool) {
  let store = Store(root.appending(path: "test-\(n).json"))
  var data = ListData()
  for i in 0..<n {
    data.items.append(
      Item(title: "Task \(i)", due: now.addingTimeInterval(Double((i * 457) % 101) * 3600)))
  }
  for i in active..<n { data.items[i].done = true }
  data.showDone = show
  store.data = data
  let t = ProcessInfo.processInfo.systemUptime
  let host = NSHostingView(
    rootView: Card(store: store, collapse: {}).environment(\.locale, Locale(identifier: "zh_CN")))
  host.sizingOptions = []
  host.frame = NSRect(x: 0, y: 0, width: 354, height: 700)
  func layout() {
    host.needsLayout = true
    host.layoutSubtreeIfNeeded()
  }
  layout()
  let first = (ProcessInfo.processInfo.systemUptime - t) * 1000
  var times = [Double]()
  for i in 1...9 {
    let start = ProcessInfo.processInfo.systemUptime
    store.now = now.addingTimeInterval(Double(i) * 60)
    layout()
    times.append(1000 * (ProcessInfo.processInfo.systemUptime - start))
  }
  print(n, active, show, String(format: "first %.2f refresh %.2f", first, times.sorted()[4]))
}
print(
  "UI: total, pending, showDone, first layout ms, median of 9 refreshes ms (first case warms up)")
for (n, k, d) in [
  (5, 5, false), (10, 10, false), (1000, 10, false), (1000, 10, true), (100, 100, false),
  (500, 500, false),
] { autoreleasepool { measure(n, k, d) } }

var check = 0
func median(_ count: Int, _ work: (Int) throws -> Void) rethrows -> String {
  var results = [Double]()
  for i in 0...count {
    let t = ProcessInfo.processInfo.systemUptime
    try work(i)
    if i > 0 { results.append(1000 * (ProcessInfo.processInfo.systemUptime - t)) }
  }
  return String(format: "%.3f", results.sorted()[count / 2])
}
print("Storage: rows, grouping ms, labels ms, save ms, save with snapshot ms (medians)")
for n in [10, 100, 500, 1000] {
  let url = root.appending(path: "set-\(n)/tasks.json")
  let v = Vault(url)
  var data = try v.load()
  for i in 0..<n {
    let due = now.addingTimeInterval(Double((i * 457) % 101) * 3600)
    data.items.append(Item(title: "Task \(i)", note: "Example note", due: due))
  }
  try v.commit(data)
  let grouping = median(31) { i in
    let groups = Urgency.groups(data.items, at: now.addingTimeInterval(Double(i)))
    check += groups[.urgent]?.count ?? 0
  }
  let labels = median(15) { i in
    for item in data.items {
      check += DueText.label(item.due!, now: now.addingTimeInterval(Double(i))).utf8.count
    }
  }
  let save = try median(9) { i in
    data.draft = "draft \(i)"
    try v.commit(data)
  }
  let important = try median(5) { i in
    data.draft = "snapshot \(i)"
    try v.commit(data, important: true)
  }
  print(n, grouping, labels, save, important)
}
print("check", check)
