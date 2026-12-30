import SwiftUI

struct Rankings: View {
    let data: DashboardData
    let theme: Theme
    let tooltip: Tooltip
    let select: (String) -> Void
    let showAll: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let column = (proxy.size.width - 88) / 3.35
            HStack(alignment: .top, spacing: 44) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top) {
                        heading("常用字母")
                        Spacer()
                        Button("全部按键 ›", action: showAll)
                            .foregroundStyle(theme.mark).frame(height: 19)
                    }
                    if data.letters.isEmpty { empty }
                    ForEach(data.letters, id: \.self) { letter in
                        letterRow(letter)
                    }
                }
                .frame(width: column, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    heading(data.selection.map { "含 \(keyName($0)) 的组合键" } ?? "常用组合键")
                    if data.combos.isEmpty { empty }
                    ForEach(data.combos.indices, id: \.self) { index in
                        let combo = data.combos[index]
                        HStack(spacing: 10) {
                            Text(combo.label).fontWeight(.medium).frame(width: 74, alignment: .leading)
                            Text(combo.meaning).foregroundStyle(theme.secondary)
                            Spacer(minLength: 0)
                            number(combo.count)
                        }
                        .lineLimit(1)
                        .frame(height: 27)
                    }
                }
                .frame(width: column, alignment: .leading)
                VStack(alignment: .leading, spacing: 0) {
                    heading(data.chartTitle)
                    if let largest = data.distribution.max(), largest > 0 {
                        chart(largest)
                    } else {
                        empty
                    }
                }
                .frame(width: column * 1.35, alignment: .leading)
            }
        }
        .frame(height: 193)
    }

    private func heading(_ title: String) -> some View {
        Text(title).fontWeight(.semibold).frame(height: 19).padding(.bottom, 12)
    }

    private var empty: some View {
        Text("这段时间没有用到").foregroundStyle(theme.secondary).padding(.top, 4)
    }

    private func number(_ count: Int) -> some View {
        Text(count.formatted()).monospacedDigit().foregroundStyle(theme.secondary)
            .frame(minWidth: 52, alignment: .trailing)
    }

    private func letterRow(_ letter: String) -> some View {
        let count = data.counts[letter]!
        let largest = max(1, data.counts[data.letters[0]]!)
        let off = data.selection != nil && data.selection != letter
        return Button { select(letter) } label: {
            HStack(spacing: 10) {
                Text(letter).fontWeight(.medium).frame(width: 52, alignment: .leading)
                GeometryReader { proxy in
                    UnevenRoundedRectangle(bottomTrailingRadius: 3, topTrailingRadius: 3)
                        .fill(off ? theme.soft : theme.mark)
                        .frame(width: max(2, proxy.size.width * Double(count) / Double(largest)))
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: count)
                }
                .frame(height: 6)
                number(count)
            }
            .frame(height: 27)
            .contentShape(Rectangle())
        }
    }

    @State private var hovering: Int?

    private func chart(_ largest: Int) -> some View {
        GeometryReader { proxy in
            let n = data.distribution.count
            let gap = min(2, proxy.size.width / Double(n) / 3)
            let width = (proxy.size.width - gap * Double(n - 1)) / Double(n)
            HStack(alignment: .top, spacing: gap) {
                ForEach(data.distribution.indices, id: \.self) { index in
                    let value = data.distribution[index]
                    let labels = data.chartLabels(index)
                    let active = value == largest || hovering == index
                    VStack(spacing: 6) {
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                            .fill(active ? theme.mark : theme.soft)
                            .frame(width: min(26, width), height: 135 * 0.96 * Double(value) / Double(largest))
                            .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: value)
                            .frame(width: width, height: 135, alignment: .bottom)
                            .contentShape(Rectangle())
                            .onContinuousHover(coordinateSpace: .named("dashboard")) { phase in
                                switch phase {
                                case .active: hovering = index
                                case .ended: if hovering == index { hovering = nil }
                                }
                                tooltip.hover(phase, name: labels.tip, count: value)
                            }
                            .accessibilityLabel("\(labels.tip)，\(value.formatted()) 次")
                        Text(labels.tick)
                            .font(.system(size: 11)).foregroundStyle(theme.secondary)
                            .fixedSize().frame(width: width)
                    }
                }
            }
            .overlay(alignment: .top) {
                Rectangle().fill(theme.line).frame(height: 1).offset(y: 135)
            }
        }
        .frame(height: 162)
    }
}
