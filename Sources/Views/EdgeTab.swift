import AppKit
import SwiftUI

struct TabSignal: Equatable {
  var rush = 0
  var overdue = false
  var working = false
  var pending = false
  init(_ items: [Item], now: Date) {
    let limits = Urgency.Cutoffs(now)
    for item in items where !item.done {
      pending = true
      if let due = item.due, due < now { overdue = true }
      switch limits.category(item) {
      case .urgent: rush += 1
      case .soon: working = true
      case .later: break
      }
    }
  }
  var color: Color { rush > 0 ? .red : working ? .orange : pending ? accent : .secondary }
}
struct EdgeTab: View {
  @ObservedObject var store: Store
  let left: Bool
  let expand: () -> Void
  var body: some View {
    Button(action: expand) {
      Group {
        let signal = TabSignal(store.data.items, now: store.now)
        VStack(spacing: 5) {
          Image(systemName: "checklist").foregroundStyle(signal.color).font(
            .system(size: 16, weight: .medium))
          if signal.rush > 0 {
            Text((signal.overdue ? "!" : "") + (signal.rush > 99 ? "99+" : String(signal.rush)))
              .font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white)
              .frame(minWidth: 15).padding(.horizontal, 3).frame(height: 15).background(
                .red, in: Capsule())
          } else if signal.working {
            Circle().fill(.orange).frame(width: 6, height: 6)
          }
          Image(systemName: left ? "chevron.right" : "chevron.left")
            .font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
        }
      }.frame(width: 32, height: 66).background(Glass())
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
          RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(.white.opacity(0.28))
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).focusable(false).focusEffectDisabled()
      .pointerStyle(.link).accessibilityLabel("展开 ToDo List")
  }
}
