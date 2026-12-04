import SwiftUI

public struct MoreView: View {
    @ObservedObject var vm: EditorViewModel

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                ScrollView {
                    VStack(spacing: 14) {
                        if vm.session != nil {
                            NavigationLink {
                                PetsView(vm: vm)
                            } label: {
                                moreRow(
                                    title: "宠物解锁",
                                    subtitle: "已解锁 \(vm.pets.values.filter { $0 }.count)/\(vm.pets.count)",
                                    icon: "pawprint.fill",
                                    tint: GlassPalette.okGreen
                                )
                            }
                            .buttonStyle(.plain)

                            NavigationLink {
                                GardenRoomView(vm: vm)
                            } label: {
                                let activePlants = vm.plants.filter { !$0.plantName.isEmpty }.count
                                moreRow(
                                    title: "花圃与客厅设施",
                                    subtitle: "活跃植物 \(activePlants) 槽 · 盆位解锁 · 设施等级",
                                    icon: "leaf.fill",
                                    tint: .green
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        NavigationLink {
                            LogGuideView(vm: vm)
                        } label: {
                            moreRow(
                                title: "运行日志与使用说明",
                                subtitle: vm.logs.last ?? "查看解密与写回日志",
                                icon: "doc.text.magnifyingglass",
                                tint: GlassPalette.accent
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle("更多")
        }
    }

    private func moreRow(title: String, subtitle: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(tint.opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, tint: tint)
    }
}

public struct PetsView: View {
    @ObservedObject var vm: EditorViewModel
    @State private var query: String = ""

    private var filteredKeys: [String] {
        let cat = ChineseCatalog.shared
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vm.pets.keys.filter { k in
            guard !q.isEmpty else { return true }
            return k.lowercased().contains(q) || cat.petName(k).lowercased().contains(q)
        }.sorted { cat.petName($0) < cat.petName($1) }
    }

    public var body: some View {
        ZStack {
            LiquidGlassCanvas()
            ScrollView {
                LazyVStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button("全部解锁") { vm.setAllPets(true) }
                            .buttonStyle(LiquidGlassButtonStyle(prominent: false))
                        Button("全部取消") { vm.setAllPets(false) }
                            .buttonStyle(LiquidGlassButtonStyle(prominent: false))
                        Spacer()
                    }
                    ForEach(filteredKeys, id: \.self) { key in
                        let binding = Binding<Bool>(
                            get: { vm.pets[key] ?? false },
                            set: { vm.pets[key] = $0 }
                        )
                        Toggle(ChineseCatalog.shared.petName(key), isOn: binding)
                            .font(.subheadline.weight(.medium))
                            .tint(GlassPalette.okGreen)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .liquidGlassCard(cornerRadius: 18)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
        .navigationTitle("宠物（\(vm.pets.count)）")
        .searchable(text: $query, prompt: "搜索宠物名…")
    }
}

public struct GardenRoomView: View {
    @ObservedObject var vm: EditorViewModel

    public var body: some View {
        let catalog = ChineseCatalog.shared.plantCatalog()
        ZStack {
            LiquidGlassCanvas()
            ScrollView {
                VStack(spacing: 16) {
                    // 花圃盆位
                    VStack(alignment: .leading, spacing: 12) {
                        Label("花圃盆位解锁（3~7）", systemImage: "square.grid.2x2.fill")
                            .font(.headline)
                            .foregroundStyle(.green)
                        ForEach(GameSaveEngine.plantPotSlots, id: \.self) { n in
                            let key = "plant_pot\(n)"
                            let binding = Binding<Bool>(
                                get: { vm.itemUnlock.contains(key) },
                                set: { want in
                                    if want {
                                        if !vm.itemUnlock.contains(key) { vm.itemUnlock.append(key) }
                                    } else {
                                        vm.itemUnlock.removeAll { $0 == key }
                                    }
                                }
                            )
                            Toggle("花圃盆位 \(n)", isOn: binding)
                                .tint(.green)
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22, tint: .green)

                    // 植物槽位
                    VStack(alignment: .leading, spacing: 12) {
                        Label("植物槽位", systemImage: "leaf.fill")
                            .font(.headline)
                            .foregroundStyle(GlassPalette.okGreen)
                        Text("⚠ 生长阶段（0~4）填错可能导致异常，请对照游戏阶段再改。")
                            .font(.caption2)
                            .foregroundStyle(GlassPalette.warmAmber)

                        ForEach(vm.plants.indices, id: \.self) { i in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    GlassBadge("槽位 \(i)", tint: GlassPalette.okGreen)
                                    Spacer()
                                    Picker("植物", selection: $vm.plants[i].plantName) {
                                        Text("（空槽）").tag("")
                                        ForEach(catalog, id: \.key) { item in
                                            Text(item.name).tag(item.key)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                }
                                if !vm.plants[i].plantName.isEmpty {
                                    Stepper("生长阶段：\(vm.plants[i].state)", value: $vm.plants[i].state, in: 0...4)
                                        .font(.caption)
                                    HStack(spacing: 18) {
                                        Toggle("已浇水", isOn: $vm.plants[i].watered)
                                            .font(.caption)
                                            .tint(.blue)
                                        Toggle("已施肥", isOn: $vm.plants[i].fertilized)
                                            .font(.caption)
                                            .tint(.green)
                                    }
                                }
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(Color.primary.opacity(0.04)))
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22)

                    // 客厅设施等级
                    VStack(alignment: .leading, spacing: 12) {
                        Label("客厅设施等级（0~5）", systemImage: "house.fill")
                            .font(.headline)
                            .foregroundStyle(GlassPalette.accent)
                        ForEach(Array(vm.roomLevels.keys).sorted(), id: \.self) { key in
                            let binding = Binding<Int>(
                                get: { vm.roomLevels[key] ?? 0 },
                                set: { vm.roomLevels[key] = $0 }
                            )
                            Stepper(value: binding, in: 0...5) {
                                HStack {
                                    Text(ChineseCatalog.shared.entityName(key))
                                        .font(.subheadline)
                                    Spacer()
                                    GlassBadge("Lv.\(vm.roomLevels[key] ?? 0)", tint: GlassPalette.accent)
                                }
                            }
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("花圃与客厅")
    }
}

public struct LogGuideView: View {
    @ObservedObject var vm: EditorViewModel

    public var body: some View {
        ZStack {
            LiquidGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("安全提醒", systemImage: "shield.lefthalf.filled")
                            .font(.headline)
                            .foregroundStyle(GlassPalette.accent)
                        Text("• 导出时自动生成全新 .gamesave 文件，绝不覆盖原备份。\n• 保留包内未改动的所有 .data.new 与账号外壳信息。\n• 宝石（蓝币）保持只读不改。\n• 导入 iOS 游戏后建议先断网启动核对，确认无误再联网。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22)

                    VStack(alignment: .leading, spacing: 8) {
                        Label("运行日志", systemImage: "terminal")
                            .font(.headline)
                        if vm.logs.isEmpty {
                            Text("暂无日志")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text(vm.logs.joined(separator: "\n"))
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("日志与说明")
    }
}
