import Foundation

enum RefreshPlan {
  // The tab only shows urgency and overdue badges. The card also shows relative minutes.
  static func next(now: Date, folded: Bool, dates: [Date], calendar: Calendar = .current) -> Date {
    var next = calendar.dateInterval(of: .day, for: now)!.end
    if !folded && !dates.isEmpty {
      next = min(next, calendar.dateInterval(of: .minute, for: now)!.end)
    }
    for due in dates where due >= now { next = min(next, due.addingTimeInterval(0.1)) }
    // Urgency uses the day containing now + 24 hours, which can shift on DST days.
    let boundary = calendar.dateInterval(of: .day, for: now.addingTimeInterval(86400))!.end
      .addingTimeInterval(-86400)
    return min(next, boundary)
  }
}
