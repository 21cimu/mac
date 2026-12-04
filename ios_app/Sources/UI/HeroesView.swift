import SwiftUI

public struct HeroesView: View {
    @ObservedObject var vm: EditorViewModel
    @State private var query: String = ""

    private var filteredIndices: [Int] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cat = ChineseCatalog.shared
        return vm.heroes.indices.filter { idx in
            guard !q.isEmpty else { return true }
            let h = vm.heroes[idx]
            return h.name.lowercased().contains(q) || cat.heroName(h.name).lowercased().contains(q)
        }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                if vm.session == nil {
                    EmptySavePlaceholder()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            if vm.presets.allCharacters || vm.presets.allSkins {
                                HStack(spacing: 8) {
                                    Image(systemName: "info.circle.fill")
                                        .foregroundStyle(GlassPalette.warmAmber)
                                    Text("工作台已开启一键「全角色/全皮肤」，导出时将以一键预设优先。")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                }
                                .padding(12)
                                .liquidGlassCard(cornerRadius: 16, tint: GlassPalette.warmAmber)
                            }

                            ForEach(filteredIndices, id: \.self) { idx in
                                NavigationLink {
                                    HeroDetailView(vm: vm, heroIndex: idx)
                                } label: {
                                    heroRow(vm.heroes[idx])
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                    }
                }
            }
            .navigationTitle("角色 · 技能 · 皮肤")
            .searchable(text: $query, prompt: "搜索角色名…")
        }
    }

    private func heroRow(_ h: HeroModel) -> some View {
        let cat = ChineseCatalog.shared
        let ownedSk = h.skills.filter(\.unlocked).count
        let ownedSkin = h.skins.filter(\.owned).count
        return HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill((h.unlocked ? GlassPalette.accent : Color.gray).opacity(0.18))
                    .frame(width: 44, height: 44)
                Image(systemName: h.unlocked ? "person.fill.checkmark" : "person.fill")
                    .foregroundStyle(h.unlocked ? GlassPalette.accent : .secondary)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(cat.heroName(h.name))
                        .font(.headline)
                        .foregroundStyle(.primary)
                    GlassBadge("Lv.\(h.level)", tint: h.unlocked ? GlassPalette.accent : .secondary)
                }
                Text("技能 \(ownedSk)/\(h.skills.count)  ·  皮肤 \(ownedSkin)/\(h.skins.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .liquidGlassCard(cornerRadius: 20)
    }
}

public struct HeroDetailView: View {
    @ObservedObject var vm: EditorViewModel
    let heroIndex: Int
    @State private var skinQuery: String = ""

    public var body: some View {
        let cat = ChineseCatalog.shared
        let hero = vm.heroes[heroIndex]
        ZStack {
            LiquidGlassCanvas()
            ScrollView {
                VStack(spacing: 16) {
                    // 基础状态卡片
                    VStack(spacing: 14) {
                        Toggle(isOn: $vm.heroes[heroIndex].unlocked) {
                            Label("解锁角色", systemImage: "lock.open.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        .tint(GlassPalette.accent)

                        Divider().opacity(0.35)

                        Stepper(value: $vm.heroes[heroIndex].level, in: 0...15) {
                            HStack {
                                Label("角色等级", systemImage: "arrow.up.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                GlassBadge("Lv.\(hero.level)", tint: GlassPalette.accent)
                            }
                        }
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22)

                    // 技能单项勾选卡片
                    if !hero.skills.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                let owned = hero.skills.filter(\.unlocked).count
                                Label("技能（\(owned)/\(hero.skills.count)）", systemImage: "bolt.fill")
                                    .font(.headline)
                                    .foregroundStyle(GlassPalette.warmAmber)
                                Spacer()
                                Button("全选") {
                                    vm.setAllHeroSkills(heroIndex: heroIndex, unlocked: true)
                                }
                                .font(.caption.weight(.semibold))
                                Button("全取消") {
                                    vm.setAllHeroSkills(heroIndex: heroIndex, unlocked: false)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            }

                            ForEach(vm.heroes[heroIndex].skills.indices, id: \.self) { sIdx in
                                let sk = vm.heroes[heroIndex].skills[sIdx]
                                let sname = cat.skillName(hero: hero.name, index: sk.key)
                                let title = sname.hasPrefix("技能 ") ? sname : "\(sk.key + 1)技能 · \(sname)"
                                if sIdx > 0 { Divider().opacity(0.3) }
                                Toggle(title, isOn: $vm.heroes[heroIndex].skills[sIdx].unlocked)
                                    .font(.subheadline)
                                    .tint(GlassPalette.warmAmber)
                            }
                        }
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 22, tint: GlassPalette.warmAmber)
                    }

                    // 皮肤单项勾选卡片
                    if !hero.skins.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                let owned = hero.skins.filter(\.owned).count
                                Label("皮肤（\(owned)/\(hero.skins.count)）", systemImage: "sparkles")
                                    .font(.headline)
                                    .foregroundStyle(.purple)
                                Spacer()
                                Button("全选") {
                                    vm.setAllHeroSkins(heroIndex: heroIndex, owned: true)
                                }
                                .font(.caption.weight(.semibold))
                                Button("全取消") {
                                    vm.setAllHeroSkins(heroIndex: heroIndex, owned: false)
                                }
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            }

                            TextField("筛选皮肤名…", text: $skinQuery)
                                .textFieldStyle(.roundedBorder)

                            let q = skinQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                            let indices = vm.heroes[heroIndex].skins.indices.filter { i in
                                guard !q.isEmpty else { return true }
                                let sk = vm.heroes[heroIndex].skins[i]
                                let nm = cat.skinName(hero: hero.name, index: sk.key).lowercased()
                                return nm.contains(q) || String(sk.key).contains(q)
                            }

                            ForEach(indices, id: \.self) { i in
                                let sk = vm.heroes[heroIndex].skins[i]
                                let nm = cat.skinName(hero: hero.name, index: sk.key)
                                let label = nm.hasPrefix("皮肤 ") ? nm : "\(sk.key) · \(nm)"
                                if i != indices.first { Divider().opacity(0.25) }
                                Toggle(label, isOn: $vm.heroes[heroIndex].skins[i].owned)
                                    .font(.subheadline)
                                    .tint(.purple)
                            }
                        }
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 22, tint: .purple)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle(cat.heroName(hero.name))
        .navigationBarTitleDisplayMode(.inline)
    }
}

public struct EmptySavePlaceholder: View {
    public init() {}

    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("尚未载入 .gamesave 存档包")
                .font(.headline)
            Text("请先在「工作台」选择一个存档包")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(28)
        .liquidGlassCard(cornerRadius: 24)
        .padding(32)
    }
}
