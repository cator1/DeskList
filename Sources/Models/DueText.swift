import Foundation

enum DueText {
  static func label(_ due: Date, now: Date, done: Bool = false, calendar: Calendar = .current)
    -> String
  {
    let seconds = due.timeIntervalSince(now)
    if !done && seconds < 0 {
      let late = Int(-seconds)
      if late < 60 { return "刚刚逾期" }
      let amount =
        late >= 86400 ? "\(late/86400) 天" : (late >= 3600 ? "\(late/3600) 小时" : "\(late/60) 分钟")
      return "已逾期 " + amount
    }
    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .weekday], from: due)
    let time = String(format: "%02d:%02d", parts.hour!, parts.minute!)
    let days = calendar.dateComponents(
      [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)
    ).day!
    let date =
      (calendar.component(.year, from: now) == parts.year ? "" : "\(parts.year!)年")
      + "\(parts.month!)月\(parts.day!)日"
    if done { return date + " " + time }
    if days == 0 {
      let minutes = max(1, Int(ceil(seconds / 60)))
      let rest =
        minutes < 60
        ? "\(minutes) 分钟" : "\(minutes/60) 小时" + (minutes % 60 == 0 ? "" : " \(minutes%60) 分")
      return "今天 " + time + " · 剩余 " + rest
    }
    if days == 1 { return "明天 " + time }
    let day = days <= 7 ? "周" + ["日", "一", "二", "三", "四", "五", "六"][parts.weekday! - 1] : date
    return day + " " + time + " · 剩余 \(days) 天"
  }
}
