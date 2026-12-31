import Foundation

enum RefreshPlan {
  // Keep day changes and deadline crossings active even without a visible card.
  static func next(
    now: Date, folded: Bool, dates: [Date], visible: Bool = true,
    calendar: Calendar = .current
  ) -> Date {
    let midnight = calendar.dateInterval(of: .day, for: now)!.end
    // Rush uses the day containing now + 24 hours, including across DST transitions.
    let boundary = calendar.dateInterval(of: .day, for: now.addingTimeInterval(86400))!.end
      .addingTimeInterval(-86400)
    var next = min(midnight, boundary)
    let relative = visible && !folded
    for due in dates {
      let remaining = due.timeIntervalSince(now)
      if remaining >= 0 {
        next = min(next, due.addingTimeInterval(0.1))
        // DueText rounds remaining minutes up, with a minimum of one.
        if relative && due < midnight && remaining > 60 {
          next = min(next, due.addingTimeInterval(-(ceil(remaining / 60) - 1) * 60))
        }
      } else if relative {
        let elapsed = -remaining
        let unit: TimeInterval = elapsed < 3600 ? 60 : (elapsed < 86400 ? 3600 : 86400)
        next = min(next, due.addingTimeInterval((floor(elapsed / unit) + 1) * unit))
      }
    }
    return next
  }
}
