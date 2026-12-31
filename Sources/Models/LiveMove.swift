import AppKit
import SwiftUI

struct RowFrames: PreferenceKey {
  static let defaultValue: [UUID: CGRect] = [:]
  static func reduce(value: inout [UUID: CGRect], nextValue: () -> [UUID: CGRect]) {
    value.merge(nextValue(), uniquingKeysWith: { _, new in new })
  }
}
struct LiveMove {
  let source: UUID
  let frames: [UUID: CGRect]
  let startScroll: CGFloat
  var finger: CGFloat = 0
  var translation: CGFloat = 0
  var offset: CGFloat = 0
  var target: UUID
  init?(_ id: UUID, group: [Item], frames: [UUID: CGRect], scroll: CGFloat) {
    let ids = Set(group.map(\.id))
    let selected = frames.filter { ids.contains($0.key) }
    guard selected[id] != nil, selected.count > 1 else { return nil }
    self.frames = selected
    source = id
    target = id
    startScroll = scroll
  }
  mutating func update(scroll: CGFloat) {
    guard let origin = frames[source] else { return }
    let y = translation + scroll - startScroll
    let low = frames.values.map(\.minY).min()! - origin.minY
    let high = frames.values.map(\.maxY).max()! - origin.maxY
    offset = min(high, max(low, y))
    target = source
    var travel: CGFloat = 0
    for (id, rect) in frames where id != source {
      let delta = offset > 0 ? rect.midY - origin.maxY : rect.midY - origin.minY
      if (offset > 0 && delta > travel && delta <= offset)
        || (offset < 0 && delta < travel && delta >= offset)
      {
        travel = delta
        target = id
      }
    }
  }
  func displacement(_ id: UUID) -> CGFloat {
    if id == source { return offset }
    guard let initial = frames[source], let end = frames[target], let row = frames[id] else {
      return 0
    }
    if row.midY > initial.midY && row.midY <= end.midY { return -initial.height }
    if row.midY < initial.midY && row.midY >= end.midY { return initial.height }
    return 0
  }
}
struct ScrollMetrics: Equatable {
  var y: CGFloat = 0
  var height: CGFloat = 0
  var maxY: CGFloat = 0
}
