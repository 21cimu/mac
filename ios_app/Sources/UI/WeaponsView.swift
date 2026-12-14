import SwiftUI

public struct WeaponsView: View {
    enum SubTab: String, CaseIterable, Identifiable {
        case records = "获取次数"
        case skins = "武器皮肤"
        var id: String { rawValue }
    }

    @ObservedObject var vm: EditorViewModel
    @State private var tab: SubTab = .records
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

    private var filteredWeaponSkins: [WeaponSkinState] {
        let cat = ChineseCatalog.shared
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return vm.weaponSkins.filter { ws in
            guard !q.isEmpty else { return true }
            let nm = cat.entityName(ws.weaponKey).lowercased()
            return ws.weaponKey.lowercased().contains(q)
                || nm.contains(q)
                || ws.availableSkins.contains { $0.lowercased().contains(q) }
        }.sorted { a, b in
            let aOwned = !a.unlockedSkins.isEmpty
            let bOwned = !b.unlockedSkins.isEmpty
            if aOwned != bOwned { return aOwned && !bOwned }
            return cat.entityName(a.weaponKey) < cat.entityName(b.weaponKey)
        }
    }

    private var ownedSkinTotal: Int {
        vm.weaponSkins.reduce(0) { $0 + $1.unlockedSkins.count }
    }

    private var availableSkinTotal: Int {
        vm.weaponSkins.reduce(0) { $0 + $1.availableSkins.count }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                if vm.session == nil {
                    EmptySavePlaceholder()
                } else {
                    VStack(spacing: 10) {
                        Picker("分类", selection: $tab) {
                            Text("获取次数（\(vm.weaponUsedTimes.count)）").tag(SubTab.records)
                            Text("武器皮肤（\(ownedSkinTotal)/\(availableSkinTotal)）").tag(SubTab.skins)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

                        switch tab {
                        case .records:
                            recordsBody
                        case .skins:
                            skinsBody
                        }
                    }
                }
            }
            .navigationTitle(tab == .records ? "武器记录（\(vm.weaponUsedTimes.count)）" : "武器皮肤（\(ownedSkinTotal)/\(availableSkinTotal)）")
            .searchable(text: $query, prompt: tab == .records ? "搜索武器名称或编号…" : "搜索带皮肤的武器名或编号…")
            .sheet(item: $editingWeapon) { item in
                QuantityEditorSheet(
                    title: item.title,
                    rawKey: item.key,
                    initialValue: item.count,
                    iconURL: WikiAssetStore.shared.weaponSpriteURL(weaponKey: item.key),
                    fallbackSystemImage: "flame.fill"
                ) { newVal in
                    vm.weaponUsedTimes[item.key] = newVal
                    vm.hapticLight()
                }
                .presentationDetents([.medium])
            }
        }
    }

    @ViewBuilder
    private var recordsBody: some View {
        if vm.weaponUsedTimes.isEmpty {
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
            Spacer()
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
                        let iconURL = WikiAssetStore.shared.weaponSpriteURL(weaponKey: key)
                        Button {
                            editingWeapon = WeaponEditItem(key: key, title: title, count: cur)
                        } label: {
                            HStack(spacing: 12) {
                                WikiThumbnailView(
                                    url: iconURL,
                                    isPixelArt: true,
                                    fallbackSystemImage: "flame.fill",
                                    fallbackTint: cur >= 8 ? GlassPalette.okGreen : .orange,
                                    size: 40,
                                    cornerRadius: 10
                                )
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

    @ViewBuilder
    private var skinsBody: some View {
        if vm.weaponSkins.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "paintbrush")
                    .font(.system(size: 38))
                    .foregroundStyle(.secondary)
                Text("暂无可编辑的武器皮肤目录")
                    .font(.headline)
                Text("请确认词库 strings.json 已包含 weapon_skins")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(26)
            .liquidGlassCard(cornerRadius: 24)
            .padding(32)
            Spacer()
        } else {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if vm.presets.allWeaponSkins && !vm.initialPresets.allWeaponSkins {
                        HStack(spacing: 8) {
                            Image(systemName: "info.circle.fill")
                                .foregroundStyle(.pink)
                            Text("工作台已开启一键「全武器皮肤解锁」，导出时将自动解锁全部 \(availableSkinTotal) 款武器皮肤。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                        }
                        .padding(12)
                        .liquidGlassCard(cornerRadius: 16, tint: .pink)
                    }

                    HStack(spacing: 10) {
                        Button("全部解锁") { vm.setAllWeaponSkins(true) }
                            .buttonStyle(LiquidGlassButtonStyle(prominent: false, tint: .pink))
                        Button("全部取消") { vm.setAllWeaponSkins(false) }
                            .buttonStyle(LiquidGlassButtonStyle(prominent: false))
                        Spacer()
                        GlassBadge("\(filteredWeaponSkins.count) 把武器", tint: .pink)
                    }

                    ForEach(filteredWeaponSkins) { ws in
                        weaponSkinCard(ws)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
        }
    }

    private func weaponSkinCard(_ ws: WeaponSkinState) -> some View {
        let cat = ChineseCatalog.shared
        let title = cat.entityName(ws.weaponKey)
        let unlockedSet = Set(ws.unlockedSkins)
        let activeIconURL: URL? = {
            if ws.currentSkinIndex > 0 {
                let sid = "\(ws.weaponKey)_s_\(ws.currentSkinIndex)"
                return WikiAssetStore.shared.weaponSkinSpriteURL(skinID: sid, weaponKey: ws.weaponKey)
            }
            return WikiAssetStore.shared.weaponSpriteURL(weaponKey: ws.weaponKey)
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                WikiThumbnailView(
                    url: activeIconURL,
                    isPixelArt: true,
                    fallbackSystemImage: "paintbrush.fill",
                    fallbackTint: unlockedSet.isEmpty ? .secondary : .pink,
                    size: 44,
                    cornerRadius: 12,
                    dimmed: unlockedSet.isEmpty
                )
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                        GlassBadge(
                            "\(unlockedSet.count)/\(ws.availableSkins.count)",
                            tint: unlockedSet.count == ws.availableSkins.count ? GlassPalette.okGreen : .pink
                        )
                    }
                    HStack(spacing: 6) {
                        Text(ws.weaponKey)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                        if ws.currentSkinIndex > 0 {
                            GlassBadge("当前：皮肤 \(ws.currentSkinIndex)", tint: .purple)
                        } else {
                            Text("当前：默认外观")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer(minLength: 0)
                if ws.currentSkinIndex > 0 {
                    Button("还原默认") {
                        vm.setWeaponCurrentSkin(weaponKey: ws.weaponKey, skinIndex: 0)
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }

            Divider().opacity(0.28)

            ForEach(ws.availableSkins, id: \.self) { sid in
                let isOwned = unlockedSet.contains(sid)
                let sIdx = cat.weaponSkinIndex(from: sid) ?? 1
                let isEquipped = isOwned && (ws.currentSkinIndex == sIdx)
                let skinURL = WikiAssetStore.shared.weaponSkinSpriteURL(skinID: sid, weaponKey: ws.weaponKey)

                HStack(spacing: 10) {
                    WikiThumbnailView(
                        url: skinURL,
                        isPixelArt: true,
                        fallbackSystemImage: "sparkles",
                        fallbackTint: .pink,
                        size: 34,
                        cornerRadius: 9,
                        dimmed: !isOwned
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cat.weaponSkinLabel(sid))
                            .font(.caption.weight(.semibold))
                        Text(sid)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)

                    if isOwned {
                        Button {
                            vm.setWeaponCurrentSkin(weaponKey: ws.weaponKey, skinIndex: isEquipped ? 0 : sIdx)
                        } label: {
                            GlassBadge(
                                isEquipped ? "已装备" : "装备",
                                tint: isEquipped ? GlassPalette.okGreen : .purple
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Toggle(sid, isOn: Binding(
                        get: { isOwned },
                        set: { newVal in
                            vm.setWeaponSkinUnlocked(weaponKey: ws.weaponKey, skinID: sid, unlocked: newVal)
                        }
                    ))
                    .labelsHidden()
                    .tint(.pink)
                }
            }
        }
        .padding(14)
        .liquidGlassCard(cornerRadius: 20, tint: unlockedSet.isEmpty ? nil : .pink)
    }
}
