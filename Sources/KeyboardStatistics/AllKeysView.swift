import StatsCore
import SwiftUI

struct AllKeysView: View {
    let data: DashboardData
    let theme: Theme
    let back: () -> Void

    var body: some View {
        let groups = KeyGroup.grouped(data.report.keyCounts)
        let used = groups.values.reduce(0) { $0 + $1.count }
        let unused = data.rank.filter { data.counts[$0] == 0 }.map(keyName)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button("‹ 返回", action: back)
                    .foregroundStyle(theme.secondary)
                    .keyboardShortcut(.escape, modifiers: [])
                Text("全部按键").font(.system(size: 26, weight: .semibold)).padding(.top, 10)
                Text("共 \(data.report.total.formatted()) 次，用到 \(used) 个键")
                    .font(.system(size: 14)).foregroundStyle(theme.secondary).padding(.top, 6)
                if used == 0 {
                    Text("这段时间还没有数据").foregroundStyle(theme.secondary)
                        .frame(maxWidth: .infinity).padding(.top, 48)
                } else {
                    HStack(alignment: .top, spacing: 42) {
                        ForEach(KeyGroup.allCases, id: \.self) { group in
                            column(group.rawValue, groups[group] ?? [:])
                        }
                    }
                    .padding(.top, 30)
                    if !unused.isEmpty {
                        Rectangle().fill(theme.line).frame(height: 1).padding(.vertical, 14)
                        Text("还没用到：\(unused.joined(separator: "　"))")
                            .foregroundStyle(theme.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 40).padding(.vertical, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func column(_ title: String, _ counts: [String: Int]) -> some View {
        let rows = counts.sorted { (-$0.value, keyName($0.key)) < (-$1.value, keyName($1.key)) }
        return VStack(spacing: 0) {
            HStack {
                Text(title).fontWeight(.semibold)
                Spacer()
                Text(counts.values.reduce(0, +).formatted()).foregroundStyle(theme.secondary)
            }
            .padding(.bottom, 10)
            ForEach(rows, id: \.key) { label, count in
                let percent = Double(count) * 100 / Double(data.report.total)
                HStack(spacing: 6) {
                    Text(keyName(label)).frame(width: 66, alignment: .leading)
                    GeometryReader { proxy in
                        UnevenRoundedRectangle(bottomTrailingRadius: 3, topTrailingRadius: 3)
                            .fill(theme.mark)
                            .frame(width: max(2, proxy.size.width * Double(count) / Double(rows[0].value)))
                    }
                    .frame(height: 6)
                    Text(count.formatted()).frame(minWidth: 50, alignment: .trailing)
                    Text(percent < 0.1 ? "<0.1%" : String(format: "%.1f%%", percent))
                        .foregroundStyle(theme.secondary).frame(width: 52, alignment: .trailing)
                }
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.8).frame(height: 27)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
