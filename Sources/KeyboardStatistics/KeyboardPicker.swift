import StatsCore
import SwiftUI

struct KeyboardPicker: View {
    let model: AppDelegate
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var entries: [KeyboardEntry] = []
    @FocusState private var searching: Bool

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let common = model.layouts.filter { term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) }
        let matches = term.isEmpty ? entries : entries.filter {
            $0.name.localizedCaseInsensitiveContains(term) || $0.vendor.localizedCaseInsensitiveContains(term)
        }
        VStack(spacing: 0) {
            HStack {
                Text("选择键盘配列").font(.headline)
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.bottom, 12)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索键盘名称或厂商", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                if !query.isEmpty {
                    Button { query = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("清除搜索")
                }
            }
            .padding(8)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 7))
            row(nil, "自动识别")
                .padding(.vertical, 6)
            Divider()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !common.isEmpty {
                        heading("常用")
                        ForEach(common) { row($0.id, $0.name) }
                    }
                    if !matches.isEmpty {
                        heading("全部键盘")
                        ForEach(matches) { row($0.id, $0.name, $0.vendor) }
                    }
                    if common.isEmpty && matches.isEmpty {
                        Text("未找到匹配的键盘").foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity).padding(.top, 48)
                    }
                }
                .padding(.trailing, 8)
            }
            .id(term)
        }
        .padding(20)
        .frame(width: 540, height: 560)
        .onAppear {
            entries = try! model.catalog.entries()
            searching = true
        }
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.subheadline.bold()).foregroundStyle(.secondary)
            .padding(.top, 14).padding(.bottom, 6)
    }

    private func row(_ id: String?, _ name: String, _ vendor: String = "") -> some View {
        let selected = model.manualLayoutID == id
        return Button {
            model.manualLayoutID = id
            dismiss()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").foregroundStyle(Color.accentColor).opacity(selected ? 1 : 0)
                Text(name).multilineTextAlignment(.leading)
                Spacer(minLength: 12)
                if !vendor.isEmpty {
                    Text(vendor).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .padding(.vertical, 7).padding(.horizontal, 8)
            .background(Color.accentColor.opacity(selected ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
