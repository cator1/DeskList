import AppKit
import SwiftUI

struct Item: Identifiable, Codable {
  var id = UUID()
  var title: String
  var note = ""
  var due: Date?
  var manualRush: Bool?
  var done = false
  var created = Date()
  var rank: Int?
  var rankedGroup: String?
}
enum Urgency: String, CaseIterable {
  case urgent = "Rush"
  case soon = "Working"
  case later = "Future Work"
  var subtitle: String {
    switch self {
    case .urgent: return "别睡了"
    case .soon: return "该动了"
    case .later: return "再躺会"
    }
  }
  var color: Color {
    switch self {
    case .urgent: return .red
    case .soon: return .orange
    case .later: return .teal
    }
  }
  struct Cutoffs {
    let urgentEnd: Date
    let soonEnd: Date
    init(_ now: Date, calendar: Calendar = .current) {
      let nextWeek = calendar.date(byAdding: .weekOfYear, value: 1, to: now)!
      urgentEnd = calendar.dateInterval(of: .day, for: now.addingTimeInterval(24 * 3600))!.end
      soonEnd = calendar.dateInterval(of: .day, for: nextWeek)!.end
    }
    func category(_ item: Item) -> Urgency {
      item.manualRush == true ? .urgent : classify(item.due)
    }
    func classify(_ due: Date?) -> Urgency {
      guard let due else { return .later }
      if due < urgentEnd { return .urgent }
      return due < soonEnd ? .soon : .later
    }
  }
  func range(at now: Date) -> String {
    let limits = Cutoffs(now)
    func day(_ date: Date) -> String {
      date.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN")))
    }
    switch self {
    case .urgent: return "截至" + day(limits.urgentEnd.addingTimeInterval(-1)) + "（含当天）或标为紧急"
    case .soon:
      return day(limits.urgentEnd) + "至" + day(limits.soonEnd.addingTimeInterval(-1)) + "（含当天）"
    case .later: return day(limits.soonEnd) + "起或无截止时间"
    }
  }
  static func classify(_ due: Date?, at now: Date) -> Self {
    Cutoffs(now).classify(due)
  }
  static func hasRush(_ items: [Item], at now: Date) -> Bool {
    let limits = Cutoffs(now)
    return items.contains { !$0.done && limits.category($0) == .urgent }
  }
  static func visible(_ groups: [Self: [Item]], selection: Self?) -> [Item] {
    if let level = selection { return groups[level] ?? [] }
    return allCases.flatMap { groups[$0] ?? [] }
  }
  static func groups(_ items: [Item], at now: Date) -> [Self: [Item]] {
    let pending = items.filter { !$0.done }.sorted {
      ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture)
    }
    let limits = Cutoffs(now)
    var groups = Dictionary(grouping: pending) { limits.category($0) }
    for (level, items) in groups {
      let positions = items.indices.filter {
        items[$0].rankedGroup == level.rawValue && items[$0].rank != nil
      }
      let sorted = positions.map { items[$0] }.sorted { $0.rank! < $1.rank! }
      for (index, item) in zip(positions, sorted) { groups[level]?[index] = item }
    }
    return groups
  }
}
struct ListData: Codable {
  var schemaVersion: Int? = 2
  var deletedItems: [DeletedTask]? = []
  var items: [Item] = []
  var draft = ""
  var draftDue: Date?
  var draftRush: Bool?
  var draftNote: String?
  var showDone = false
}

struct DeletedTask: Codable, Identifiable {
  var item: Item
  var deletedAt: Date
  var position: Int
  var id: UUID { item.id }
  var expiry: Date {
    Calendar.current.date(byAdding: .day, value: 30, to: deletedAt) ?? .distantFuture
  }
}
extension ListData {
  var trash: [DeletedTask] {
    get { deletedItems ?? [] }
    set { deletedItems = newValue }
  }
  mutating func discard(_ id: UUID, at date: Date) {
    guard let i = items.firstIndex(where: { $0.id == id }) else { return }
    let entry = DeletedTask(item: items.remove(at: i), deletedAt: date, position: i)
    trash.insert(entry, at: 0)
  }
  mutating func recover(_ id: UUID?, at date: Date) {
    for entry in trash where (id == nil || entry.id == id) && entry.expiry > date {
      items.insert(entry.item, at: min(max(0, entry.position), items.count))
      trash.removeAll { $0.id == entry.id }
    }
  }
  mutating func expire(_ date: Date) { trash.removeAll { $0.expiry <= date } }
}
