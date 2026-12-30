import ServiceManagement
import StatsCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppDelegate
    @AppStorage("palette") private var palette = Palette.berry
    @State private var login = SMAppService.mainApp.status == .enabled
    @State private var choosing = false
    @State private var confirming = false
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Toggle("开机启动", isOn: Binding(get: { login }, set: { setLogin($0) }))
                    .toggleStyle(.switch)
                Picker("菜单栏显示", selection: $model.iconOnly) {
                    Text("图标和次数").tag(false)
                    Text("只显示图标").tag(true)
                }
                .pickerStyle(.segmented)
                LabeledContent("键盘配列") {
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(model.layout.name).lineLimit(1).truncationMode(.middle)
                            .help(model.layout.name)
                        Text(model.manualLayoutID != nil ? "手动选择" :
                             model.layout.id == "tkl-87" ? "自动识别，未识别到键盘" : "自动识别")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Button("选择…") { choosing = true }
                }
                LabeledContent("热力图配色") {
                    HStack(spacing: 4) {
                        ForEach(Palette.allCases, id: \.self) { option in
                            Button { palette = option; model.setIcon(option) } label: {
                                HStack(spacing: 6) {
                                    Circle().fill(option.color(0.56, 0.17)).frame(width: 10, height: 10)
                                    Text(option.name)
                                }
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(.primary.opacity(option == palette ? 0.09 : 0),
                                            in: RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(option == palette ? .isSelected : [])
                        }
                    }
                }
            }
            Section {
                LabeledContent("本机统计数据") {
                    Button("清空数据…", role: .destructive) { confirming = true }
                }
            } footer: {
                Text("只在这台 Mac 上保存按小时汇总的次数。")
            }
        }
        .formStyle(.grouped)
        .frame(width: 450, height: 340)
        .sheet(isPresented: $choosing) { KeyboardPicker(model: model) }
        .alert("清空全部统计数据？", isPresented: $confirming) {
            Button("取消", role: .cancel) {}
            Button("清空数据", role: .destructive) {
                do { try model.clearData() }
                catch { self.error = "清空失败，请检查数据目录的写入权限。" }
            }
        } message: {
            Text("将删除这台 Mac 上的全部按键和组合键统计，包括尚未保存的次数。清空后无法恢复。")
        }
        .alert("操作失败", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好", role: .cancel) {}
        } message: { Text(error ?? "") }
    }

    private func setLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        do {
            if enabled { try service.register() } else { try service.unregister() }
            if service.status == .requiresApproval {
                error = "请在系统设置的“登录项与扩展”中允许键盘统计开机启动。"
            }
        } catch {
            self.error = error.localizedDescription
        }
        login = service.status == .enabled
    }
}

struct GuideView: View {
    let theme: Theme
    let request: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: "keyboard")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(theme.mark)
                .padding(.bottom, 24)
            Text("开启输入监控").font(.system(size: 26, weight: .semibold))
            Text("当前未在统计。需要这项权限，才能在你使用其他 App 时统计按键次数。")
                .font(.system(size: 15))
                .foregroundStyle(theme.secondary)
                .padding(.top, 12)
            VStack(alignment: .leading, spacing: 16) {
                Label("按小时、按 App 汇总按键和组合键次数。", systemImage: "chart.bar")
                Label("不保存输入内容、按键顺序或每次按键的时间。", systemImage: "lock")
                Label("数据只保存在这台 Mac 上，不会上传。", systemImage: "desktopcomputer")
            }
            .font(.system(size: 14))
            .labelStyle(GuideLabelStyle(color: theme.mark))
            .padding(24)
            .background(theme.control, in: RoundedRectangle(cornerRadius: 14))
            .padding(.vertical, 30)
            Button(action: request) {
                Text("打开系统设置")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .frame(height: 38)
                    .background(theme.palette.color(0.56, 0.17), in: RoundedRectangle(cornerRadius: 9))
            }
            .buttonStyle(.plain)
            Text("允许“键盘统计”后会自动开始统计。")
                .foregroundStyle(theme.secondary).padding(.top, 12)
        }
    }
}

private struct GuideLabelStyle: LabelStyle {
    let color: Color

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.icon.foregroundStyle(color).frame(width: 20)
            configuration.title
        }
    }
}
