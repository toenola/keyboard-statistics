import StatsCore
import SwiftUI

struct DashboardView: View {
    let model: AppDelegate
    let keyboardAspect: Double
    private var layout: KeyboardLayout { model.layout }
    @AppStorage("palette") private var palette = Palette.berry
    @Environment(\.colorScheme) private var scheme
    @State private var allKeys = false
    @State private var tooltip = Tooltip()

    private var theme: Theme { Theme(dark: scheme == .dark, palette: palette) }

    var body: some View {
        Group {
            if let report = model.report {
                if !model.hasPermission && !report.hasData {
                    GuideView(theme: theme, request: model.requestPermission)
                } else {
                    dashboard(DashboardData(report, layout: layout, range: model.range,
                                            offset: model.offset, selection: model.selection))
                }
            } else {
                Text("无法读取统计数据")
            }
        }
        .font(.system(size: 13))
        .foregroundStyle(theme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.window)
        .ignoresSafeArea()
    }

    private func dashboard(_ data: DashboardData) -> some View {
        VStack(spacing: 0) {
            header(data)
            if allKeys {
                AllKeysView(data: data, theme: theme) { allKeys = false }
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        hero(data)
                        Heatmap(layout: layout, areaAspect: keyboardAspect, data: data,
                                theme: theme, model: model, tooltip: tooltip)
                            .id(layout.id)
                            .onChange(of: layout.id) { tooltip.position = nil }
                            .padding(.horizontal, 32)
                            .padding(.top, 14)
                        if !data.outside.isEmpty {
                            Text("不在此配列上：\(data.outside)")
                                .font(.system(size: 12))
                                .foregroundStyle(theme.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 40)
                                .padding(.top, 4)
                        }
                        Rectangle().fill(theme.line).frame(height: 1)
                            .padding(.horizontal, 40)
                            .padding(.top, data.outside.isEmpty ? 20 : 12)
                        if data.report.total == 0 {
                            Text("这段时间还没有数据")
                                .foregroundStyle(theme.secondary)
                                .padding(.top, 48)
                        } else {
                            Rankings(data: data, theme: theme, tooltip: tooltip, select: model.select) {
                                model.selection = nil
                                tooltip.position = nil
                                allKeys = true
                            }
                                .padding(.horizontal, 40)
                                .padding(.top, 22)
                                .padding(.bottom, 30)
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .coordinateSpace(name: "dashboard")
        .overlay { TooltipView(tooltip: tooltip, theme: theme) }
        .buttonStyle(.plain)
    }

    private func header(_ data: DashboardData) -> some View {
        HStack(spacing: 14) {
            HStack(spacing: 0) {
                rangeButton("日", .day)
                rangeButton("周", .week)
                rangeButton("月", .month)
                rangeButton("全部", .all)
            }
            .padding(2)
            .background(theme.control, in: RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 2) {
                step(-1, enabled: data.report.period.canGoBack)
                Text(data.periodLabel).fontWeight(.medium).frame(minWidth: 124)
                step(1, enabled: data.report.period.canGoForward)
            }
            Spacer(minLength: 0)
            if !model.hasPermission {
                Button(action: model.requestPermission) {
                    Label("未在统计，检查输入监控", systemImage: "exclamationmark.circle")
                        .font(.system(size: 12)).foregroundStyle(theme.secondary)
                }
            }
            Menu {
                Button("所有 App") { model.filterBy(nil) }
                ForEach(model.apps, id: \.id) { app in
                    Button(app.name) { model.filterBy(app) }
                }
            } label: {
                HStack {
                    Text(model.filter?.name ?? "所有 App").lineLimit(1).frame(maxWidth: 152, alignment: .leading)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 10))
                }
                .padding(.horizontal, 12)
                .frame(minWidth: 112, minHeight: 30)
                .background(theme.control, in: RoundedRectangle(cornerRadius: 7))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("按 App 筛选")
        }
        .padding(.leading, 90)
        .padding(.trailing, 16)
        .frame(height: 54)
    }

    private func rangeButton(_ label: String, _ range: StatsRange) -> some View {
        let active = model.range == range
        return Button { model.show(range) } label: {
            Text(label)
                .padding(.horizontal, 14)
                .frame(height: 26)
                .foregroundStyle(active ? theme.ink : theme.secondary)
                .background {
                    if active {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(theme.selected)
                            .shadow(color: .black.opacity(0.14), radius: 1, y: 1)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func step(_ delta: Int, enabled: Bool) -> some View {
        Button { model.show(model.range, offset: model.offset + delta) } label: {
            Text(delta < 0 ? "‹" : "›")
                .font(.system(size: 17))
                .frame(width: 26, height: 26)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(delta < 0 ? "上一段" : "下一段")
    }

    private func hero(_ data: DashboardData) -> some View {
        HStack(alignment: .bottom, spacing: 24) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(data.number.formatted())
                        .font(.system(size: 56, weight: .semibold))
                        .monospacedDigit()
                        .tracking(-1.4)
                    Text(data.selection.map { "次 \(keyName($0))" } ?? "次按键")
                        .font(.system(size: 15))
                        .foregroundStyle(theme.secondary)
                }
                .frame(height: 56)
                Text(data.subtitle)
                    .font(.system(size: 14))
                    .foregroundStyle(theme.secondary)
                    .frame(height: 20)
            }
            Spacer()
            if data.selection != nil {
                Button { model.selection = nil } label: {
                    Text("显示全部按键")
                        .padding(.horizontal, 12).frame(height: 29)
                        .background(theme.control, in: RoundedRectangle(cornerRadius: 7))
                }
                .keyboardShortcut(.escape, modifiers: [])
            } else {
                HStack(spacing: 8) {
                    Text("少")
                    LinearGradient(colors: [0, 0.25, 0.5, 0.75, 1].map { theme.heat($0).fill },
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 112, height: 8).clipShape(Capsule())
                    Text("多")
                }
                .font(.system(size: 12))
                .foregroundStyle(theme.secondary)
            }
        }
        .padding(.horizontal, 40)
        .frame(height: 108, alignment: .bottom)
    }
}

@MainActor @Observable
final class Tooltip {
    var position: CGPoint?
    var name = ""
    var count: Int?

    func hover(_ phase: HoverPhase, name: String, count: Int?) {
        switch phase {
        case .active(let point):
            position = point
            self.name = name
            self.count = count
        case .ended:
            if self.name == name { position = nil }
        }
    }
}

private struct TooltipView: View {
    let tooltip: Tooltip
    let theme: Theme

    var body: some View {
        GeometryReader { proxy in
            if let point = tooltip.position {
                let width = proxy.size.width
                VStack(alignment: .leading, spacing: 2) {
                    if let count = tooltip.count {
                        Text("\(count.formatted()) 次")
                            .font(.system(size: 14, weight: .bold)).monospacedDigit()
                    }
                    Text(tooltip.name).font(.system(size: 12))
                }
                .foregroundStyle(theme.window)
                .padding(.vertical, 6).padding(.horizontal, 10)
                .background(theme.ink, in: RoundedRectangle(cornerRadius: 7))
                .fixedSize()
                .visualEffect { content, size in
                    content.offset(x: min(point.x + 14, width - size.size.width - 8),
                                   y: max(8, point.y - size.size.height - 12))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
