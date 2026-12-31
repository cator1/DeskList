import SwiftUI

struct ListHeading: View {
  let date: Date
  let composing: Bool
  let count: Int
  let rush: Bool

  private var tint: Color {
    rush ? Color(red: 0.86, green: 0.20, blue: 0.17) : accent
  }

  private var countBadge: some View {
    Text("\(count)")
      .font(.system(size: 17, weight: .semibold, design: .rounded))
      .foregroundStyle(tint)
      .lineLimit(1).minimumScaleFactor(0.45)
      .contentTransition(.numericText(value: Double(count)))
      .padding(.horizontal, 6).frame(minWidth: 28, minHeight: 28)
      .background(tint.opacity(0.14), in: Capsule())
      .accessibilityLabel("未完成 \(count) 项")
  }

  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 4) {
        Text(date, format: .dateTime.month().day().weekday(.wide))
          .font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        HStack(spacing: 10) {
          Text(composing ? "新建任务" : "Todo List")
            .font(.system(size: composing ? 23 : 31, weight: .bold)).fixedSize()
          if !composing { countBadge }
        }
      }
      Spacer(minLength: 0)
    }
  }
}
