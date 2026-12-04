import SwiftUI

public struct WeaponsView: View {
    @ObservedObject var vm: EditorViewModel
    @State private var query: String = ""
    @State private var editingWeapon: WeaponEditItem?

    struct WeaponEditItem: Identifiable {
        let key: String
        let title: String
        let count: Int
        var id: String { key }
    }

    private var filteredKeys: [String] {
        let cat = ChineseCatalog.shared
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vm.weaponUsedTimes.keys.filter { k in
            guard !q.isEmpty else { return true }
            return k.lowercased().contains(q) || cat.entityName(k).lowercased().contains(q)
        }.sorted { cat.entityName($0) < cat.entityName($1) }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                if vm.session == nil {
                    EmptySavePlaceholder()
                } else if vm.weaponUsedTimes.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "flame")
                            .font(.system(size: 38))
                            .foregroundStyle(.secondary)
                        Text("未检测到武器获取记录")
                            .font(.headline)
                        Text("当前存档包中缺少统计分片或尚未拾取武器")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(26)
                    .liquidGlassCard(cornerRadius: 24)
                    .padding(32)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            HStack {
                                Toggle(isOn: $vm.presets.weaponForgePlus8) {
                                    Label("一键全部武器获取次数 +8", systemImage: "hammer.fill")
                                        .font(.subheadline.weight(.semibold))
                                }
                                .tint(.orange)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .liquidGlassCard(cornerRadius: 18, tint: .orange)

                            ForEach(filteredKeys, id: \.self) { key in
                                let title = ChineseCatalog.shared.entityName(key)
                                let cur = vm.weaponUsedTimes[key] ?? 0
                                Button {
                                    editingWeapon = WeaponEditItem(key: key, title: title, count: cur)
                                } label: {
                                    HStack {
                                        Text(title)
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        GlassBadge("\(cur) 次", tint: cur >= 8 ? GlassPalette.okGreen : GlassPalette.accent)
                                        Image(systemName: "pencil")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .liquidGlassCard(cornerRadius: 18)
                                    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                }
            }
            .navigationTitle("武器记录（\(vm.weaponUsedTimes.count)）")
            .searchable(text: $query, prompt: "搜索武器名称或编号…")
            .sheet(item: $editingWeapon) { item in
                QuantityEditorSheet(
                    title: item.title,
                    rawKey: item.key,
                    initialValue: item.count
                ) { newVal in
                    vm.weaponUsedTimes[item.key] = newVal
                    vm.hapticLight()
                }
                .presentationDetents([.medium])
            }
        }
    }
}
