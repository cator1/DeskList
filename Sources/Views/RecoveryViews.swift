import SwiftUI

struct TrashView: View {
  @ObservedObject var store: Store
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("删除后保留 30 天，恢复时会按当前时间重新分组。").foregroundStyle(.secondary)
      List(store.data.trash) { entry in
        HStack {
          VStack(alignment: .leading, spacing: 5) {
            Text(entry.item.title.isEmpty ? "未命名任务" : entry.item.title).font(.headline)
            Text(
              "删除于 " + entry.deletedAt.formatted(date: .numeric, time: .shortened) + "  ·  "
                + entry.expiry.formatted(date: .numeric, time: .omitted) + " 到期"
            ).font(.caption).foregroundStyle(.secondary)
          }
          Spacer()
          Button("恢复") { store.recover(entry.id) }.buttonStyle(.bordered)
        }.padding(.vertical, 5)
      }.overlay { if store.data.trash.isEmpty { Text("暂无最近删除的任务").foregroundStyle(.secondary) } }
      HStack {
        Button("清空回收站", role: .destructive) {
          if Dialog.ask(
            "清空最近删除？", "将移除全部 \(store.data.trash.count) 条已删除记录。历史备份会按原保留规则轮换。", ["取消", "清空"]) == 1
          {
            store.clearTrash()
          }
        }
        Spacer()
        Button("全部恢复") { store.recover(nil) }.buttonStyle(.borderedProminent)
      }.disabled(store.data.trash.isEmpty || store.locked)
      if !store.error.isEmpty { Text(store.error).foregroundStyle(.red) }
    }.padding(18)
  }
}

struct HistoryView: View {
  @ObservedObject var store: Store
  @State private var entries: [ArchiveEntry] = []
  @State private var warning = ""
  @State private var selected: ListData?
  @State private var name = ""
  func refresh() {
    do {
      try store.access { v in
        try v.archives.scan()
        entries = v.archives.entries
        warning = v.archives.invalid.isEmpty ? "" : "已跳过 \(v.archives.invalid.count) 份未通过校验的文件"
      }
    } catch { warning = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading) {
      if let selected {
        HStack {
          Button("返回") {
            self.selected = nil
            refresh()
          }
          Text(name).font(.headline)
        }.padding([.top, .horizontal])
        PreviewView(store: store, source: selected)
      } else {
        HStack {
          Text("本地备份").font(.title2.bold())
          Spacer()
          Button("刷新") { refresh() }
        }.padding([.top, .horizontal])
        if !warning.isEmpty { Text(warning).foregroundStyle(.orange).padding(.horizontal) }
        List(entries, id: \.file) { entry in
          HStack {
            VStack(alignment: .leading, spacing: 4) {
              Text(entry.name).font(.headline)
              Text(
                "\(entry.count) 条任务 · "
                  + ByteCountFormatter.string(fromByteCount: Int64(entry.bytes), countStyle: .file)
              ).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button("预览") {
              do {
                selected = try store.access { try $0.readEntry(entry) }
                name = entry.name
              } catch { Dialog.ask("无法读取", error.localizedDescription) }
            }.buttonStyle(.bordered)
          }.padding(.vertical, 5)
        }.overlay { if entries.isEmpty { Text("暂无可用备份").foregroundStyle(.secondary) } }
      }
    }.onAppear { refresh() }
  }
}
struct PreviewView: View {
  @ObservedObject var store: Store
  let source: ListData
  @State private var query = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(source.summary).foregroundStyle(.secondary)
      TextField("搜索标题或详情", text: $query).textFieldStyle(.roundedBorder)
      List(
        (source.items + source.trash.map(\.item)).filter {
          query.isEmpty || ($0.title + " " + $0.note).localizedCaseInsensitiveContains(query)
        }
      ) { item in
        HStack(alignment: .top) {
          VStack(alignment: .leading, spacing: 5) {
            Text(item.title.isEmpty ? "未命名任务" : item.title).bold()
            Text(
              (source.trash.contains { $0.id == item.id } ? "最近删除" : item.done ? "已完成" : "待办")
                + (item.manualRush == true ? " · Rush" : "")
                + (item.due.map { " · " + $0.formatted() } ?? "")
            ).font(.caption).foregroundStyle(.secondary)
            if !item.note.isEmpty { Text(item.note).textSelection(.enabled) }
          }
          Spacer()
          Button("恢复此项") {
            let exists = (store.data.items + store.data.trash.map(\.item)).contains {
              $0.id == item.id
            }
            let answer = Dialog.ask(
              "恢复这条任务？", item.title, exists ? ["取消", "替换原任务", "另存一条"] : ["取消", "恢复"])
            if answer == 1 || answer == 2 {
              apply(Recovery.merge(item, into: store.data, copy: answer == 2))
            }
          }.buttonStyle(.bordered).disabled(store.locked)
        }.padding(.vertical, 6)
      }
      HStack {
        Text("整体恢复会替换当前清单、草稿和最近删除。").font(.caption).foregroundStyle(.secondary)
        Spacer()
        Button("整体恢复…") {
          if Dialog.ask(
            "确认替换全部数据？",
            "当前  " + store.data.summary + "\n备份  " + source.summary
              + "\n恢复前将保护现有文件。已过期的删除记录不会重新加入回收站。", ["取消", "确认恢复"]) == 1
          {
            apply(source)
          }
        }.buttonStyle(.borderedProminent)
      }
    }.padding(16)
  }
  func apply(_ next: ListData) {
    do {
      try store.replace(next)
      Dialog.ask("已恢复", store.data.summary)
    } catch { Dialog.ask("恢复未完成", error.localizedDescription) }
  }
}
