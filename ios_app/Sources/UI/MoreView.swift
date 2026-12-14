import SwiftUI

public struct MoreView: View {
    @ObservedObject var vm: EditorViewModel

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                ScrollView {
                    VStack(spacing: 14) {
                        // 本次修改与历史时间线模块
                        NavigationLink {
                            ChangeTimelineView(vm: vm)
                        } label: {
                            let pending = vm.pendingChangeCount()
                            let histCount = vm.exportHistory.count
                            let sub: String = {
                                if pending > 0 {
                                    return "本次待写入 \(pending) 项变更 · 历史记录 \(histCount) 次"
                                }
                                return histCount > 0 ? "已记录 \(histCount) 次改档时间线" : "查看本次新增与历史改档时间线"
                            }()
                            moreRow(
                                title: "修改时间线",
                                subtitle: sub,
                                icon: "clock.arrow.circlepath",
                                tint: GlassPalette.warmAmber,
                                badge: pending > 0 ? "+\(pending)" : nil
                            )
                        }
                        .buttonStyle(.plain)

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

    private func moreRow(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        badge: String? = nil
    ) -> some View {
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
                HStack(spacing: 8) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    if let badge {
                        GlassBadge(badge, tint: tint)
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .liquidGlassCard(cornerRadius: 20, tint: tint)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

/// 本次新增/修改内容 + 历史改档时间线
public struct ChangeTimelineView: View {
    @ObservedObject var vm: EditorViewModel

    private static let timeFmt: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "MM-dd HH:mm"
        return df
    }()

    public var body: some View {
        let pending = vm.buildPendingChangeItems()
        ZStack {
            LiquidGlassCanvas()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Section 1: 本次待导出修改
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("本次修改内容（待导出）", systemImage: "sparkles")
                                .font(.headline)
                                .foregroundStyle(GlassPalette.accent)
                            Spacer()
                            GlassBadge("\(pending.count) 项", tint: pending.isEmpty ? .secondary : GlassPalette.okGreen)
                        }

                        if pending.isEmpty {
                            Text(vm.session == nil ? "尚未载入存档包" : "本次尚未修改任何内容，改动角色、技能、物品或战令后会实时显示在这里。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 6)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(pending.enumerated()), id: \.element.id) { idx, item in
                                    HStack(alignment: .top, spacing: 12) {
                                        // 竖向时间线轨道
                                        VStack(spacing: 0) {
                                            ZStack {
                                                Circle()
                                                    .fill(item.tint.opacity(0.22))
                                                    .frame(width: 28, height: 28)
                                                Image(systemName: item.icon)
                                                    .font(.caption.weight(.bold))
                                                    .foregroundStyle(item.tint)
                                            }
                                            if idx < pending.count - 1 {
                                                Rectangle()
                                                    .fill(item.tint.opacity(0.28))
                                                    .frame(width: 2)
                                                    .frame(minHeight: 24)
                                            }
                                        }
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                GlassBadge(item.category, tint: item.tint)
                                                Text(item.title)
                                                    .font(.subheadline.weight(.semibold))
                                            }
                                            Text(item.detail)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(.bottom, idx < pending.count - 1 ? 14 : 2)
                                        Spacer(minLength: 0)
                                    }
                                }
                            }
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22, tint: GlassPalette.accent)

                    // Section 2: 历史改档时间线
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label("历史改档时间线", systemImage: "clock.fill")
                                .font(.headline)
                                .foregroundStyle(GlassPalette.warmAmber)
                            Spacer()
                            if !vm.exportHistory.isEmpty {
                                Button("清空") {
                                    vm.clearExportHistory()
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            }
                        }

                        if vm.exportHistory.isEmpty {
                            Text("导出 .gamesave 后会自动把每次新增与修改明细按时间顺序记录在这里。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 6)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(vm.exportHistory.enumerated()), id: \.element.id) { idx, rec in
                                    HStack(alignment: .top, spacing: 12) {
                                        VStack(spacing: 0) {
                                            Circle()
                                                .fill(GlassPalette.warmAmber.gradient)
                                                .frame(width: 12, height: 12)
                                                .padding(.top, 5)
                                            if idx < vm.exportHistory.count - 1 {
                                                Rectangle()
                                                    .fill(GlassPalette.warmAmber.opacity(0.32))
                                                    .frame(width: 2)
                                                    .frame(maxHeight: .infinity)
                                            }
                                        }
                                        VStack(alignment: .leading, spacing: 6) {
                                            HStack(spacing: 8) {
                                                Text(Self.timeFmt.string(from: rec.date))
                                                    .font(.caption.monospacedDigit().weight(.bold))
                                                    .foregroundStyle(GlassPalette.warmAmber)
                                                GlassBadge("UID \(rec.uid)", tint: GlassPalette.accent)
                                            }
                                            Text(rec.exportedFileName)
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                                .truncationMode(.middle)
                                            VStack(alignment: .leading, spacing: 3) {
                                                ForEach(Array(rec.items.enumerated()), id: \.offset) { _, line in
                                                    Text("• \(line)")
                                                        .font(.caption2)
                                                        .foregroundStyle(.secondary)
                                                }
                                            }
                                            .padding(10)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.04)))
                                        }
                                        .padding(.bottom, idx < vm.exportHistory.count - 1 ? 16 : 2)
                                    }
                                }
                            }
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22, tint: GlassPalette.warmAmber)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("修改时间线")
        .navigationBarTitleDisplayMode(.inline)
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
                        let owned = vm.pets[key] ?? false
                        let binding = Binding<Bool>(
                            get: { vm.pets[key] ?? false },
                            set: { vm.pets[key] = $0 }
                        )
                        Toggle(isOn: binding) {
                            HStack(spacing: 12) {
                                WikiThumbnailView(
                                    url: WikiAssetStore.shared.petSpriteURL(petKey: key),
                                    isPixelArt: true,
                                    fallbackSystemImage: "pawprint.fill",
                                    fallbackTint: GlassPalette.okGreen,
                                    size: 40,
                                    cornerRadius: 11,
                                    dimmed: !owned
                                )
                                Text(ChineseCatalog.shared.petName(key))
                                    .font(.subheadline.weight(.medium))
                            }
                        }
                        .tint(GlassPalette.okGreen)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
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
                                set: { want in vm.setSinglePlantPot(n, unlocked: want) }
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
                                HStack(spacing: 10) {
                                    if !vm.plants[i].plantName.isEmpty {
                                        let match = WikiAssetStore.shared.itemAsset(for: vm.plants[i].plantName)
                                        WikiThumbnailView(
                                            url: match?.url,
                                            isPixelArt: true,
                                            fallbackSystemImage: "leaf.fill",
                                            fallbackTint: GlassPalette.okGreen,
                                            size: 32,
                                            cornerRadius: 8
                                        )
                                    }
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
                                HStack(spacing: 10) {
                                    let match = WikiAssetStore.shared.itemAsset(for: key)
                                    WikiThumbnailView(
                                        url: match?.url,
                                        isPixelArt: true,
                                        fallbackSystemImage: "house.fill",
                                        fallbackTint: GlassPalette.accent,
                                        size: 32,
                                        cornerRadius: 8
                                    )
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
                        Label("离线图鉴资产", systemImage: "photo.on.rectangle.angled")
                            .font(.headline)
                            .foregroundStyle(.purple)
                        if let meta = WikiAssetStore.shared.meta, let total = meta.totalFiles, total > 0 {
                            let mb = Double(meta.totalBytes ?? 0) / (1024.0 * 1024.0)
                            let c = meta.counts ?? [:]
                            Text(String(
                                format: "已离线内置 %d 张图鉴图片（约 %.1f MB）\n角色/皮肤 %d · 技能 %d · 宠物 %d · 武器 %d · 武器皮肤 %d · 物品 %d",
                                total, mb,
                                c["heroes"] ?? 0, c["skills"] ?? 0, c["pets"] ?? 0, c["weapons"] ?? 0, c["weapon_skins"] ?? 0, c["items"] ?? 0
                            ))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else if WikiAssetStore.shared.hasAssets {
                            Text("已检测到离线 WikiAssets 资源包。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            Text("当前为轻量无图包；打包前运行 scripts/sync_wiki_assets.py 即可自动内置全图鉴离线图片。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22, tint: .purple)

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
