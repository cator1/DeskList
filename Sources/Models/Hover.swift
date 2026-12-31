import Foundation

struct Hover {
  var exited: TimeInterval?
  var reached = false
  var blocked = false
  mutating func update(now: TimeInterval, folded: Bool, onTab: Bool, onCard: Bool, protected: Bool)
    -> Bool?
  {
    if folded {
      if !onTab { blocked = false }
      return onTab && !blocked && !protected ? false : nil
    }
    if onCard { reached = true }
    if protected || onCard || (!reached && onTab) {
      exited = nil
      return nil
    }
    let start = exited ?? now
    exited = start
    return now - start >= 5.0 ? true : nil
  }
}
