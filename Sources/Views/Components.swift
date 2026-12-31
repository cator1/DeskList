import AppKit
import SwiftUI

struct Glass: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let v = NSVisualEffectView()
    v.blendingMode = .behindWindow
    v.material = .popover
    v.state = .active
    return v
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
struct Grip: NSViewRepresentable {
  class Handle: NSView {
    override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  }
  func makeNSView(context: Context) -> Handle { Handle() }
  func updateNSView(_ view: Handle, context: Context) {}
}
let initialHeight: CGFloat = 333
let accent = Color(nsColor: .systemBlue)
struct HoverFeedback: ViewModifier {
  @Environment(\.isEnabled) var enabled
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State private var over = false
  var rowHighlight = false
  var pressed = false
  var tint = accent
  func body(content: Content) -> some View {
    let lit = enabled && (over || pressed)
    return
      content
      .background {
        RoundedRectangle(cornerRadius: 9, style: .continuous)
          .fill(tint.opacity(lit ? (pressed ? 0.24 : 0.14) : 0))
          .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
              .strokeBorder(tint.opacity(lit && !rowHighlight ? 0.30 : 0), lineWidth: 1)
          )
          .padding(.horizontal, -3).padding(.vertical, rowHighlight ? 0 : -3).allowsHitTesting(
            false)
      }
      .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
      .contentShape(Rectangle())
      .pointerStyle(enabled ? .link : nil)
      .onHover { over = $0 }
      .onDisappear { over = false }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: lit)
  }
}
struct HintStyle: ButtonStyle {
  var tint = accent
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.modifier(HoverFeedback(pressed: configuration.isPressed, tint: tint))
  }
}
struct RushDot: View {
  @Binding var flag: Bool?
  @State private var hovering = false
  var body: some View {
    let active = flag == true
    Button {
      flag = active ? nil : true
    } label: {
      Circle().fill(active ? Color.red : Color.clear)
        .overlay(
          Circle().strokeBorder(
            hovering ? Color.red : .secondary,
            style: StrokeStyle(lineWidth: 1.35, lineCap: .round, dash: [1.5, 2.5])
          )
          .opacity(active ? 0 : 1)
        )
        .frame(width: 14, height: 14)
        .frame(width: 22, height: 22)
        .background(Circle().fill(Color.red.opacity(hovering ? 0.12 : 0)))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain).focusEffectDisabled().pointerStyle(.link)
    .onHover { hovering = $0 }
    .accessibilityLabel(active ? "取消手动紧急" : "标记为紧急")
    .accessibilityAddTraits(active ? .isSelected : [])
    .padding(.top, -3)
  }
}
struct Deadline: View {
  @Binding var due: Date?
  var body: some View {
    HStack(spacing: 8) {
      Text("DDL").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary).frame(
        width: 36, alignment: .leading)
      if let date = due {
        DatePicker(
          "截止时间", selection: Binding(get: { due ?? date }, set: { due = $0 }),
          displayedComponents: [.date, .hourAndMinute]
        )
        .datePickerStyle(.field).labelsHidden().fixedSize()
        Spacer(minLength: 0)
        Button {
          due = nil
        } label: {
          Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
        }.accessibilityLabel("清除截止时间")
      } else {
        Button {
          due = Calendar.current.date(bySettingHour: 23, minute: 59, second: 0, of: .now)
        } label: {
          Label("设置截止时间", systemImage: "calendar.badge.plus").foregroundStyle(accent)
        }
        Spacer()
      }
    }.frame(minHeight: 30)
  }
}
struct UrgencyTab: View {
  let level: Urgency
  let count: Int
  let selected: Bool
  let action: () -> Void
  @State private var hovering = false
  var body: some View {
    Button(action: action) {
      VStack(spacing: 0) {
        Text(level.rawValue).font(.system(size: 14, weight: .semibold))
          .overlay(alignment: .leading) {
            Circle().fill(level.color.gradient).frame(width: 9, height: 9).offset(x: -14)
          }
          .padding(.leading, 14)
          .padding(.horizontal, 7).frame(height: 30)
          .background(
            RoundedRectangle(cornerRadius: 9)
              .fill(selected ? Color(nsColor: .controlBackgroundColor) : .clear)
          )
          .overlay(RoundedRectangle(cornerRadius: 9).fill(accent.opacity(hovering ? 0.14 : 0)))
          .padding(.bottom, 5)
        HStack(spacing: 5) {
          Text(level.subtitle).font(.system(size: 11, weight: .medium))
          Text("\(count)").font(.system(size: 11, weight: .semibold, design: .rounded))
        }
        .padding(.leading, 14)
        .foregroundStyle(.secondary).frame(height: 25)
      }.lineLimit(1).minimumScaleFactor(0.85).contentShape(Rectangle())
    }
    .buttonStyle(.plain).pointerStyle(.link)
    .onHover { hovering = $0 }
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}
