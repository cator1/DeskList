import AppKit
import SwiftUI

struct Card: View {
  var resize: (CGFloat) -> Void = { _ in }
  @State var fading = Set<UUID>()
  private struct UndoNotice {
    let id: UUID
    let deleted: Bool
    let token = UUID()
  }
  @State private var notices: [UndoNotice] = []

  private var latestNotice: UndoNotice? {
    notices.last { notice in
      if notice.deleted { return store.data.trash.contains { $0.id == notice.id } }
      return !fading.contains(notice.id)
        && store.data.items.contains { $0.id == notice.id && $0.done }
    }
  }

  private func offerUndo(_ id: UUID, deleted: Bool) {
    let notice = UndoNotice(id: id, deleted: deleted)
    notices.removeAll { $0.id == id }
    notices.append(notice)
    // Completion feedback appears after the row finishes fading.
    let delay = deleted ? 0.0 : 0.6
    if !deleted {
      DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
        guard notices.contains(where: { $0.token == notice.token }) else { return }
        withAnimation(motion) { _ = fading.remove(id) }
      }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + delay + 5) {
      withAnimation(motion) { notices.removeAll { $0.token == notice.token } }
    }
  }

  func deleteTask(_ id: UUID) {
    withAnimation(motion) {
      store.discard(id)
      guard store.data.trash.first?.id == id else { return }
      expanded = nil
      fading.remove(id)
      offerUndo(id, deleted: true)
    }
  }

  private func undo(_ notice: UndoNotice) {
    guard notice.deleted else { return restore(notice.id) }
    withAnimation(motion) {
      store.recover(notice.id)
      notices.removeAll { $0.token == notice.token }
    }
  }
  @State var rowFrames: [UUID: CGRect] = [:]
  @State var drag: LiveMove?
  @State var metrics = ScrollMetrics()
  @State var position = ScrollPosition(edge: .top)
  @GestureState private var gripping = false
  private func follow(_ item: Item, delta: CGFloat, finger: CGFloat) {
    if drag == nil {
      let now = Date()
      let level = Urgency.Cutoffs(now).category(item)
      let group = Urgency.groups(store.data.items, at: now)[level] ?? []
      drag = LiveMove(item.id, group: group, frames: rowFrames, scroll: metrics.y)
    }
    guard var next = drag, next.source == item.id else { return }
    next.translation = delta
    next.finger = finger
    next.update(scroll: metrics.y)
    drag = next
  }
  private func finishMove() {
    guard let current = drag else { return }
    withAnimation(reduce ? nil : .easeOut(duration: 0.16)) {
      if current.target != current.source {
        store.move(current.source, onto: current.target, at: .now)
      }
      drag = nil
    }
  }
  func reorderGesture(_ item: Item) -> some Gesture {
    DragGesture(minimumDistance: 2, coordinateSpace: .named("listViewport"))
      .updating($gripping) { _, state, _ in state = true }
      .onChanged { value in follow(item, delta: value.translation.height, finger: value.location.y)
      }
      .onEnded { value in
        follow(item, delta: value.translation.height, finger: value.location.y)
        finishMove()
      }
  }
  private var edgeTarget: CGFloat? {
    guard let current = drag, metrics.maxY > 0 else { return nil }
    let y = current.finger
    let step = y < 28 ? max(-9, (y - 28) / 3) : min(9, max(0, (y - metrics.height + 28) / 3))
    guard step != 0 else { return nil }
    let next = min(metrics.maxY, max(0, metrics.y + step))
    return next != metrics.y ? next : nil
  }
  @Environment(\.accessibilityReduceMotion) var reduce
  var motion: Animation? { reduce ? nil : .easeInOut(duration: 0.22) }
  func complete(_ id: UUID) {
    guard let i = store.data.items.firstIndex(where: { $0.id == id }) else { return }
    if store.data.items[i].done {
      restore(id)
      return
    }
    withAnimation(motion) {
      expanded = nil
      fading.insert(id)
      store.data.items[i].done = true
      offerUndo(id, deleted: false)
    }
  }
  func restore(_ id: UUID) {
    withAnimation(motion) {
      fading.remove(id)
      notices.removeAll { $0.id == id }
      if let i = store.data.items.firstIndex(where: { $0.id == id }) {
        store.data.items[i].done = false
        if selection != nil { selection = Urgency.Cutoffs(.now).category(store.data.items[i]) }
      }
    }
  }
  @ObservedObject var store: Store
  var collapse: () -> Void
  @State var composing = false
  @State var selection: Urgency? = nil
  @State var expanded: UUID?
  @FocusState private var writing: Bool
  var body: some View {
    let index = store.taskIndex(fading: fading)
    let tasks = store.data.items
    let clock = RowClock(store.now)
    let finished = index.finished
    let remaining = tasks.count - finished
    VStack(spacing: 0) {
      ListHeading(
        date: store.now, composing: composing, count: remaining,
        rush: index.hasRush
      ).overlay(Grip())
        .padding(.trailing, 40)
        .overlay(alignment: .trailing) {
          Button(action: collapse) {
            Image(systemName: "arrow.down.right.and.arrow.up.left")
              .font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
              .frame(width: 28, height: 28).background(.primary.opacity(0.07), in: Circle())
              .contentShape(Circle())
          }
          .focusEffectDisabled()
          .accessibilityLabel("收起到侧边")
        }.padding(.bottom, 15)
      if composing {
        ScrollView(.vertical, showsIndicators: false) {
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              Text("标题").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(
                width: 36, alignment: .leading)
              TextField(
                "任务名称",
                text: Binding(
                  get: { store.data.draft }, set: { value in store.editText { $0.draft = value } })
              ).font(.system(size: 15, weight: .medium))
                .focused($writing).onSubmit { submit() }
            }.frame(height: 30)
            Divider()
            Deadline(due: $store.data.draftDue)
            Divider()
            HStack(alignment: .top) {
              Text("详情").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(
                width: 36, alignment: .leading)
              RushDot(flag: $store.data.draftRush)
              TextField(
                "补充说明（选填）",
                text: Binding(
                  get: { store.data.draftNote ?? "" },
                  set: { value in store.editText { $0.draftNote = value } }), axis: .vertical
              )
              .lineLimit(4...5).font(.system(size: 14))
            }.padding(.top, 3)
          }.padding(13).background(.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
        }
        .onAppear {
          resize(410)
          writing = true
        }
        Spacer(minLength: 8)
        HStack {
          Button("返回") { composing = false }
          Spacer()
          Button {
            submit()
          } label: {
            Text("添加任务").fontWeight(.semibold).padding(.horizontal, 16).frame(height: 32)
              .foregroundStyle(.white).background(accent, in: Capsule())
          }.disabled(blank).opacity(blank ? 0.45 : 1).keyboardShortcut(.return, modifiers: .command)

        }
      } else {
        Group {
          let groups = index.groups
          let active = selection
          let selectedRows = active.flatMap { groups[$0] } ?? []
          VStack(spacing: 0) {
            HStack(spacing: 0) {
              ForEach(Urgency.allCases, id: \.self) { level in
                if level != .urgent { Spacer(minLength: 0) }
                UrgencyTab(
                  level: level, count: index.counts[level, default: 0],
                  selected: active == level
                ) {
                  selection = active == level ? nil : level
                  expanded = nil
                }
              }
            }.overlay(alignment: .top) {
              Rectangle().fill(.primary.opacity(0.17)).frame(height: 1).offset(y: 34)
                .allowsHitTesting(false)
            }.padding(.vertical, 3)
            Text(active?.range(at: store.now) ?? "全部事项").font(.caption).foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 4).padding(
                .top, 12
              ).padding(.bottom, 6)
            ScrollView(.vertical, showsIndicators: false) {
              VStack(spacing: 0) {
                if active == nil ? groups.isEmpty : selectedRows.isEmpty {
                  Text(active == nil ? "暂无待办事项" : "本栏暂无任务").font(.callout).foregroundStyle(
                    .secondary
                  )
                  .frame(maxWidth: .infinity).padding(.vertical, 30)
                }
                if active == nil {
                  ForEach(Urgency.allCases, id: \.self) { level in
                    if let section = groups[level], !section.isEmpty {
                      Capsule().fill(level.color.opacity(0.58))
                        .frame(height: 1).padding(.vertical, 4)
                        .accessibilityLabel(level.rawValue)
                      ForEach(section) { ref in
                        row(
                          tasks[ref.offset], clock: clock, divider: ref.id != section.last?.id,
                          sortable: section.count > 1)
                      }
                    }
                  }
                } else {
                  ForEach(selectedRows) { ref in
                    row(tasks[ref.offset], clock: clock, sortable: selectedRows.count > 1)
                  }
                }
                if store.data.showDone && finished > 0 {
                  Text("已完成").font(.caption).foregroundStyle(.secondary).frame(
                    maxWidth: .infinity, alignment: .leading
                  ).padding(.vertical, 10)
                  LazyVStack(spacing: 0) {
                    ForEach(index.completed) { ref in
                      row(tasks[ref.offset], clock: clock)
                    }
                  }
                }
              }.padding(.bottom, 8)
                .onGeometryChange(for: CGFloat.self) {
                  $0.size.height
                } action: { height in
                  resize(max(initialHeight, ceil(height) + 252))
                }
                .coordinateSpace(name: "rowCanvas")
                .onPreferenceChange(RowFrames.self) { rowFrames = $0 }
            }
            .coordinateSpace(name: "listViewport")
            .scrollPosition($position)
            .onScrollGeometryChange(for: ScrollMetrics.self) { g in
              ScrollMetrics(
                y: g.contentOffset.y, height: g.containerSize.height,
                maxY: max(0, g.contentSize.height - g.containerSize.height))
            } action: { _, m in
              metrics = m
              if var current = drag {
                current.update(scroll: m.y)
                drag = current
              }
            }
            .task(id: edgeTarget != nil) {
              while !Task.isCancelled, let next = edgeTarget {
                position.scrollTo(y: next)
                try? await Task.sleep(for: .milliseconds(20))
              }
            }
            .onChange(of: gripping) { _, down in
              if !down && drag != nil { withAnimation(motion) { drag = nil } }
            }
            .onChange(of: active) { _, _ in position.scrollTo(edge: .top) }
            .scrollIndicators(.hidden).id(active)
          }
        }

        Divider()
        HStack {
          Button {
            store.data.showDone.toggle()
          } label: {
            HStack(spacing: 5) {
              Image(systemName: store.data.showDone ? "chevron.down" : "chevron.right").font(
                .system(size: 10, weight: .bold))
              Text("已完成  \(finished)")
            }
          }
          Spacer()
          if let notice = latestNotice {
            Button {
              undo(notice)
            } label: {
              HStack(spacing: 5) {
                if notice.deleted {
                  Image(systemName: "trash")
                  Text("已删除")
                } else {
                  Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                  Text("已完成")
                }
                Text("撤销").foregroundStyle(accent)
              }
            }.transition(.opacity.combined(with: .move(edge: .bottom)))
            Spacer()
          }
          Button {
            composing = true
          } label: {
            Label("新建", systemImage: "plus").foregroundStyle(accent)
          }

        }.foregroundStyle(.secondary).font(.system(size: 12, weight: .medium)).padding(.top, 12)
      }
      if !store.error.isEmpty { Text(store.error).font(.caption).foregroundStyle(.red) }
    }
    .disabled(store.locked).buttonStyle(HintStyle()).textFieldStyle(.plain)
    .padding(18).frame(width: 354).frame(maxHeight: .infinity, alignment: .top)
    .background(Glass()).clipShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(.white.opacity(0.28))
    )
  }
  var blank: Bool { store.data.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  func submit() {
    guard !blank else {
      writing = true
      return
    }
    store.add()
    if selection != nil, let created = store.data.items.first {
      selection = Urgency.Cutoffs(.now).category(created)
    }
    composing = false
    expanded = nil
  }
}
