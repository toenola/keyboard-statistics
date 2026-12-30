import Combine
import StatsCore
import SwiftUI

struct Heatmap: View {
    let layout: KeyboardLayout
    let areaAspect: Double
    let data: DashboardData
    let theme: Theme
    let model: AppDelegate
    let tooltip: Tooltip

    var body: some View {
        GeometryReader { geometry in
            let bounds = layout.bounds
            let size = geometry.size
            let unit = min(size.width / bounds.width, size.height / bounds.height)
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(Rectangle()).onTapGesture { model.selection = nil }
                ForEach(layout.keys.indices, id: \.self) { i in
                    let key = layout.keys[i]
                    let center = key.point(key.width / 2, key.height / 2)
                    let label = key.label
                    KeyView(key: key, unit: unit, delay: (key.point().x - bounds.minX) * 0.014,
                            copies: layout.copies[label]!, theme: theme,
                            count: data.counts[label] ?? 0, maximum: data.maximum,
                            selected: data.selection == label,
                            dim: data.report.total > 0 && data.selection != nil
                                && data.selection != label && !data.related.contains(label),
                            model: model, tooltip: tooltip)
                        .rotationEffect(.degrees(key.rotation))
                        .position(x: size.width / 2 + (center.x - bounds.midX) * unit,
                                  y: size.height / 2 + (center.y - bounds.midY) * unit)
                }
            }
        }
        .aspectRatio(areaAspect, contentMode: .fit)
    }
}

private struct KeyView: View {
    let key: KeyCap
    let unit: Double
    let delay: Double
    let copies: Int
    let theme: Theme
    let count: Int
    let maximum: Int
    let selected: Bool
    let dim: Bool
    let model: AppDelegate
    let tooltip: Tooltip

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Bool
    @State private var hovering = false
    @State private var hit = false

    private static let numerals: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "zh-Hans")
        formatter.numberStyle = .spellOut
        return formatter
    }()

    private var copySuffix: String {
        guard copies > 1 else { return "" }
        let number = copies == 2 ? "两" : Self.numerals.string(from: NSNumber(value: copies))!
        return "，\(number)颗合计"
    }

    var body: some View {
        let label = key.label
        let fn = key.code == 63
        let scale = unit / 60
        let shape = RoundedRectangle(cornerRadius: 8 * scale, style: .circular)
        let heat = theme.heat(maximum > 0 ? pow(Double(count) / Double(maximum), 0.8) : 0)
        let name = fn ? "这颗键不会传给 Mac，无法统计" : keyName(label) + copySuffix
        let fontSize: Double = isLetter(label) ? 19 : label.count > 1 ? 13 : 17
        let highlighted = hovering || (focused && model.showsKeyboardFocus)
        let stroke = selected || hit ? theme.ink : highlighted ? theme.ink.opacity(0.45) : .clear

        ZStack {
            shape.fill(fn ? .clear : heat.fill).opacity(dim ? 0.32 : 1)
            Text(label == "Space" ? "空格" : label)
                .font(.system(size: fontSize * scale, weight: .medium))
                .foregroundStyle(fn ? theme.secondary : dim ? theme.ink : heat.text)
                .opacity(dim ? 0.55 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45).delay(delay), value: heat.fill)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2).delay(delay), value: dim)
        .frame(width: unit * key.width - 5 * scale, height: unit * key.height - 5 * scale)
        .overlay {
            if fn {
                shape.stroke(theme.line, style: StrokeStyle(lineWidth: 1.5 * scale, dash: [4, 4]))
            } else {
                shape.stroke(stroke, lineWidth: 2.5 * scale)
            }
        }
        .contentShape(shape)
        .onTapGesture {
            guard !fn else { return }
            focused = false
            model.select(label)
        }
        .focusable(!fn, interactions: .edit)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.return, .space]) { _ in
            model.select(label)
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(fn ? name : "\(name)，\(count.formatted()) 次")
        .accessibilityAddTraits(fn ? .isStaticText : selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { if !fn { model.select(label) } }
        .onContinuousHover(coordinateSpace: .named("dashboard")) { phase in
            switch phase {
            case .active: hovering = true
            case .ended: hovering = false
            }
            tooltip.hover(phase, name: name, count: fn ? nil : count)
        }
        .onReceive(model.flashes) { code in
            guard key.codes.contains(code) else { return }
            hit = true
            Task {
                try? await Task.sleep(for: .milliseconds(140))
                hit = false
            }
        }
    }
}
