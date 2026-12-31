import AppKit
import SwiftUI

// Rows with distant deadlines share the same display time for a whole day.
struct RowClock {
  let now: Date
  let day: DateInterval
  init(_ now: Date, calendar: Calendar = .current) {
    self.now = now
    day = calendar.dateInterval(of: .day, for: now)!
  }
  func displayTime(for item: Item) -> Date {
    guard !item.done, let due = item.due, due < day.end else { return day.start }
    let late = now.timeIntervalSince(due)
    if late >= 60 {
      let unit: TimeInterval = late < 3600 ? 60 : (late < 86400 ? 3600 : 86400)
      return due.addingTimeInterval(floor(late / unit) * unit)
    }
    return now
  }
}

private struct RowContent: View, Equatable {
  let card: Card
  let item: Item
  let now: Date
  let open: Bool
  let fading: Bool
  let sortable: Bool
  let divider: Bool
  let reduce: Bool
  let lifted: Bool
  let displacement: CGFloat
  let target: UUID?

  static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.item == rhs.item && lhs.now == rhs.now && lhs.open == rhs.open
      && lhs.fading == rhs.fading && lhs.sortable == rhs.sortable
      && lhs.divider == rhs.divider && lhs.reduce == rhs.reduce
      && lhs.lifted == rhs.lifted && lhs.displacement == rhs.displacement
      && lhs.target == rhs.target
  }

  var body: some View {
    card.rowContent(
      item, now: now, open: open, dimmed: fading, divider: divider, sortable: sortable
    )
    .background {
      if lifted {
        RoundedRectangle(cornerRadius: 11).fill(.regularMaterial)
          .overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(accent.opacity(0.42)))
          .shadow(color: .black.opacity(0.17), radius: 5, y: 2)
      }
    }
    .offset(y: displacement)
    .animation(
      lifted || reduce ? nil : .easeOut(duration: 0.15), value: target
    )
    .background {
      if sortable {
        GeometryReader { proxy in
          Color.clear.preference(
            key: RowFrames.self, value: [item.id: proxy.frame(in: .named("rowCanvas"))])
        }
      }
    }
    .zIndex(lifted ? 5 : 0)
    .transition(.opacity.combined(with: .offset(x: 8, y: 0)))
  }
}

extension Card {
  func field(_ id: UUID, _ key: WritableKeyPath<Item, String>) -> Binding<String> {
    Binding(
      get: { store.data.items.first { $0.id == id }?[keyPath: key] ?? "" },
      set: { value in
        if let i = store.data.items.firstIndex(where: { $0.id == id }) {
          store.editText { $0.items[i][keyPath: key] = value }
        }
      })
  }
  fileprivate func rowContent(
    _ item: Item, now: Date, open: Bool, dimmed: Bool,
    divider: Bool, sortable: Bool
  ) -> some View {
    let checked = item.done || dimmed
    return VStack(spacing: 0) {
      HStack(spacing: 10) {
        Button {
          complete(item.id)
        } label: {
          Image(systemName: checked ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 20)).foregroundStyle(checked ? accent : Color.secondary)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 23)
        }.accessibilityLabel(checked ? "恢复任务" : "标记完成")
        HStack {
          VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
              if item.manualRush == true {
                Image(systemName: "tag.fill").font(.caption).foregroundStyle(.red)
                  .accessibilityLabel("手动紧急")
              }
              Text(item.title.isEmpty ? "未命名任务" : item.title).font(.system(size: 14))
                .lineLimit(2).strikethrough(checked).foregroundStyle(
                  checked ? .secondary : .primary)
            }
            if let due = item.due {
              let overdue = !item.done && due < now
              HStack(spacing: 4) {
                Image(systemName: "clock").font(.system(size: 10))
                Text(DueText.label(due, now: now, done: item.done)).lineLimit(1).minimumScaleFactor(
                  0.84)
              }.font(.system(size: 11, weight: .medium)).foregroundStyle(
                overdue ? Color.red : Color.secondary)
            }
          }.padding(.vertical, 7)
          Spacer(minLength: 0)
          Image(systemName: open ? "chevron.up" : "chevron.down").font(
            .system(size: 11, weight: .semibold)
          ).foregroundStyle(.secondary)
        }.frame(minHeight: 44).contentShape(Rectangle())
          .modifier(HoverFeedback(rowHighlight: true))
          .onTapGesture { withAnimation(motion) { expanded = open ? nil : item.id } }
          .simultaneousGesture(
            DragGesture(minimumDistance: 12).onEnded { value in
              if value.translation.height > 15 { expanded = item.id }
              if value.translation.height < -15 { expanded = nil }
            })
        if sortable {
          ReorderHandle()
            .accessibilityLabel("组内拖动排序")
            .highPriorityGesture(reorderGesture(item))
        }
      }.padding(.horizontal, 3)
        .opacity(dimmed ? 0.62 : 1)
      if open {
        VStack(alignment: .leading, spacing: 9) {
          TextField("任务名称", text: field(item.id, \.title), axis: .vertical).font(.headline)
          Divider()
          Deadline(
            due: Binding(
              get: { store.data.items.first { $0.id == item.id }?.due },
              set: { value in
                if let i = store.data.items.firstIndex(where: { $0.id == item.id }) {
                  store.data.items[i].due = value
                }
              }))
          Divider()
          HStack(alignment: .top, spacing: 5) {
            RushDot(
              flag: Binding(
                get: { store.data.items.first { $0.id == item.id }?.manualRush },
                set: { value in
                  guard let i = store.data.items.firstIndex(where: { $0.id == item.id }) else {
                    return
                  }
                  store.data.items[i].manualRush = value
                  if selection != nil && !item.done {
                    selection = Urgency.Cutoffs(.now).category(store.data.items[i])
                  }
                }))
            TextField("添加详细信息…", text: field(item.id, \.note), axis: .vertical).lineLimit(2...)
              .fixedSize(horizontal: false, vertical: true)
          }
          NoteLinks(text: item.note)
          HStack {
            Text(item.created, format: .dateTime.month().day().hour().minute()).font(.caption)
              .foregroundStyle(.secondary)
            Spacer()
            Button {
              deleteTask(item.id)
            } label: {
              Image(systemName: "trash").foregroundStyle(.secondary)
            }.buttonStyle(HintStyle(tint: .red)).accessibilityLabel("删除任务")
          }
        }.padding(11).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12))
          .padding(.bottom, 7)
      }
      if divider { Divider().padding(.leading, 33) }
    }
  }

  func row(_ item: Item, clock: RowClock, divider: Bool = true, sortable: Bool = false) -> some View
  {
    let dimmed = fading.contains(item.id)
    var visible = item
    if dimmed { visible.done = false }
    return RowContent(
      card: self, item: visible, now: clock.displayTime(for: visible),
      open: expanded == item.id, fading: dimmed, sortable: sortable,
      divider: divider, reduce: reduce, lifted: drag?.source == item.id,
      displacement: drag?.displacement(item.id) ?? 0, target: drag?.target
    )
    .equatable()
  }
}

private struct ReorderHandle: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovering = false

  var body: some View {
    VStack(spacing: 2.5) {
      ForEach(0..<3, id: \.self) { _ in
        HStack(spacing: 2.5) {
          Circle().frame(width: 2.4, height: 2.4)
          Circle().frame(width: 2.4, height: 2.4)
        }
      }
    }
    .foregroundStyle(hovering ? Color.primary : Color.secondary)
    .scaleEffect(hovering && !reduceMotion ? 1.15 : 1)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: hovering)
    .frame(width: 17, height: 34)
    .contentShape(Rectangle())
    .onHover { hovering = $0 }
    .onDisappear { hovering = false }
  }
}
