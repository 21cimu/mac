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
                            if (vm.presets.allCharacters && !vm.initialPresets.allCharacters)
                                || (vm.presets.allSkins && !vm.initialPresets.allSkins) {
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
        let ownedSk = h.unlocked ? max(1, h.skills.filter(\.unlocked).count) : 0
        let ownedSkin = h.skins.filter { $0.key == 0 ? h.unlocked : $0.owned }.count
        return HStack(spacing: 14) {
            WikiThumbnailView(
                url: WikiAssetStore.shared.heroSpriteURL(hero: h.name, skinIndex: 0),
                isPixelArt: true,
                fallbackSystemImage: h.unlocked ? "person.fill.checkmark" : "person.fill",
                fallbackTint: h.unlocked ? GlassPalette.accent : .secondary,
                size: 48,
                cornerRadius: 14,
                dimmed: !h.unlocked
            )
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(cat.heroName(h.name))
                        .font(.headline)
                        .foregroundStyle(.primary)
                    if h.unlocked {
                        GlassBadge("Lv.\(h.level)", tint: GlassPalette.accent)
                    } else {
                        GlassBadge("未解锁", tint: .secondary)
                    }
                }
                Text(h.unlocked
                     ? "技能 \(min(ownedSk, h.skills.count))/\(h.skills.count)  ·  皮肤 \(ownedSkin)/\(h.skins.count)"
                     : "解锁后自动自带 1 技能  ·  皮肤 \(ownedSkin)/\(h.skins.count)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .liquidGlassCard(cornerRadius: 20)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

public struct HeroDetailView: View {
    @ObservedObject var vm: EditorViewModel
    let heroIndex: Int
    @State private var skinQuery: String = ""
    @State private var previewTarget: SkinPreviewTarget?

    public var body: some View {
        let cat = ChineseCatalog.shared
        let hero = vm.heroes[heroIndex]
        let ownedSk = hero.unlocked
            ? hero.skills.filter { $0.key == 0 || $0.unlocked }.count
            : 0
        let ownedSkinCount = hero.skins.filter { $0.key == 0 ? hero.unlocked : $0.owned }.count
        ZStack {
            LiquidGlassCanvas()
            ScrollView {
                VStack(spacing: 16) {
                    // 顶部角色立绘/像素横幅（点击看高清立绘）
                    HeroPortraitBanner(
                        heroKey: hero.name,
                        heroDisplayName: cat.heroName(hero.name),
                        unlocked: hero.unlocked,
                        level: hero.level,
                        ownedSkills: ownedSk,
                        totalSkills: hero.skills.count,
                        ownedSkins: ownedSkinCount,
                        totalSkins: hero.skins.count
                    ) {
                        let defaultIdx = hero.skins.firstIndex(where: { $0.key == 0 })
                        previewTarget = SkinPreviewTarget(
                            heroKey: hero.name,
                            heroDisplayName: cat.heroName(hero.name),
                            skinIndex: 0,
                            skinDisplayName: cat.skinName(hero: hero.name, index: 0),
                            skinArrayIndex: defaultIdx
                        )
                    }

                    // 基础状态卡片
                    VStack(spacing: 14) {
                        Toggle(isOn: Binding(
                            get: { vm.heroes[heroIndex].unlocked },
                            set: { vm.setHeroUnlocked(heroIndex: heroIndex, unlocked: $0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Label("解锁角色", systemImage: "lock.open.fill")
                                    .font(.subheadline.weight(.semibold))
                                Text("拥有角色后默认自带 1 技能与默认皮肤，并支持单项配置其余技能")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(GlassPalette.accent)

                        Divider().opacity(0.35)

                        Stepper(value: $vm.heroes[heroIndex].level, in: (hero.unlocked ? 1 : 0)...15) {
                            HStack {
                                Label("角色等级", systemImage: "arrow.up.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                GlassBadge("Lv.\(hero.level)", tint: GlassPalette.accent)
                            }
                        }
                        .disabled(!hero.unlocked)
                        .opacity(hero.unlocked ? 1 : 0.55)
                    }
                    .padding(18)
                    .liquidGlassCard(cornerRadius: 22)

                    // 技能单项勾选卡片（依赖先拥有角色）
                    if !hero.skills.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                let owned = hero.unlocked
                                    ? hero.skills.filter { $0.key == 0 || $0.unlocked }.count
                                    : 0
                                Label("技能（\(owned)/\(hero.skills.count)）", systemImage: "bolt.fill")
                                    .font(.headline)
                                    .foregroundStyle(hero.unlocked ? GlassPalette.warmAmber : .secondary)
                                Spacer()
                                if hero.unlocked {
                                    if hero.skills.count > 1 {
                                        Button("全选") {
                                            vm.setAllHeroSkills(heroIndex: heroIndex, unlocked: true)
                                        }
                                        .font(.caption.weight(.semibold))
                                        Button("仅保留1技能") {
                                            vm.setAllHeroSkills(heroIndex: heroIndex, unlocked: false)
                                        }
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    }
                                } else {
                                    GlassBadge("需先解锁角色", tint: .secondary)
                                }
                            }

                            if !hero.unlocked {
                                Text("当前角色尚未解锁，开启上方「解锁角色」后即可配置全部技能（默认自带 1 技能）。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            ForEach(vm.heroes[heroIndex].skills.indices, id: \.self) { sIdx in
                                let sk = vm.heroes[heroIndex].skills[sIdx]
                                let isDefaultFirst = (sk.key == 0)
                                let sname = cat.skillName(hero: hero.name, index: sk.key)
                                let rating = cat.skillRating(hero: hero.name, index: sk.key)
                                let title = sname.hasPrefix("技能 ") ? sname : "\(sk.key + 1)技能 · \(sname)"
                                if sIdx > 0 { Divider().opacity(0.3) }
                                Toggle(isOn: Binding(
                                    get: {
                                        guard vm.heroes[heroIndex].unlocked else { return false }
                                        return isDefaultFirst ? true : vm.heroes[heroIndex].skills[sIdx].unlocked
                                    },
                                    set: { newVal in
                                        vm.setHeroSkill(heroIndex: heroIndex, skillArrayIndex: sIdx, unlocked: newVal)
                                    }
                                )) {
                                    HStack(spacing: 10) {
                                        WikiThumbnailView(
                                            url: WikiAssetStore.shared.skillIconURL(hero: hero.name, skillIndex: sk.key),
                                            isPixelArt: true,
                                            fallbackSystemImage: "bolt.fill",
                                            fallbackTint: hero.unlocked ? GlassPalette.warmAmber : .secondary,
                                            size: 34,
                                            cornerRadius: 9,
                                            dimmed: !hero.unlocked
                                        )
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(title)
                                                    .font(.subheadline)
                                                if let rating {
                                                    SkillRatingBadge(rating: rating)
                                                }
                                            }
                                            if isDefaultFirst && hero.unlocked {
                                                GlassBadge("默认自带", tint: GlassPalette.okGreen)
                                            }
                                        }
                                    }
                                }
                                .tint(GlassPalette.warmAmber)
                                .disabled(!hero.unlocked || isDefaultFirst)
                            }
                        }
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 22, tint: hero.unlocked ? GlassPalette.warmAmber : nil)
                        .opacity(hero.unlocked ? 1 : 0.68)
                    }

                    // 皮肤单项勾选卡片（0 · 默认皮肤随角色解锁联动）
                    if !hero.skins.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                let owned = hero.skins.filter { $0.key == 0 ? hero.unlocked : $0.owned }.count
                                Label("皮肤（\(owned)/\(hero.skins.count)）", systemImage: "sparkles")
                                    .font(.headline)
                                    .foregroundStyle(.purple)
                                Spacer()
                                Button("全选") {
                                    vm.setAllHeroSkins(heroIndex: heroIndex, owned: true)
                                }
                                .font(.caption.weight(.semibold))
                                Button(hero.unlocked ? "仅保留默认" : "全取消") {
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
                                let isDefaultSkin = (sk.key == 0)
                                let nm = cat.skinName(hero: hero.name, index: sk.key)
                                let label = nm.hasPrefix("皮肤 ") ? nm : "\(sk.key) · \(nm)"
                                let spriteURL = WikiAssetStore.shared.heroSpriteURL(hero: hero.name, skinIndex: sk.key)
                                let artURL = WikiAssetStore.shared.heroArtURL(hero: hero.name, skinIndex: sk.key)
                                let hasAnyArt = (artURL != nil || spriteURL != nil)
                                let isOwned = isDefaultSkin ? hero.unlocked : sk.owned

                                if i != indices.first { Divider().opacity(0.25) }
                                HStack(spacing: 10) {
                                    Button {
                                        previewTarget = SkinPreviewTarget(
                                            heroKey: hero.name,
                                            heroDisplayName: cat.heroName(hero.name),
                                            skinIndex: sk.key,
                                            skinDisplayName: nm,
                                            skinArrayIndex: i
                                        )
                                    } label: {
                                        HStack(spacing: 10) {
                                            WikiThumbnailView(
                                                url: spriteURL ?? artURL,
                                                isPixelArt: spriteURL != nil,
                                                fallbackSystemImage: "sparkles",
                                                fallbackTint: .purple,
                                                size: 40,
                                                cornerRadius: 10,
                                                badgeSystemImage: artURL != nil ? "photo.fill" : nil,
                                                dimmed: !isOwned
                                            )
                                            VStack(alignment: .leading, spacing: 3) {
                                                HStack(spacing: 6) {
                                                    Text(label)
                                                        .font(.subheadline)
                                                        .foregroundStyle(.primary)
                                                        .multilineTextAlignment(.leading)
                                                    if isDefaultSkin {
                                                        GlassBadge(
                                                            hero.unlocked ? "默认自带" : "随角色解锁",
                                                            tint: hero.unlocked ? GlassPalette.okGreen : .secondary
                                                        )
                                                    }
                                                }
                                                if artURL != nil {
                                                    Text("点击查看高清立绘")
                                                        .font(.caption2)
                                                        .foregroundStyle(.purple.opacity(0.85))
                                                }
                                            }
                                            Spacer(minLength: 0)
                                        }
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(!hasAnyArt)

                                    Toggle(label, isOn: Binding(
                                        get: {
                                            isDefaultSkin ? vm.heroes[heroIndex].unlocked : vm.heroes[heroIndex].skins[i].owned
                                        },
                                        set: { newVal in
                                            vm.setHeroSkin(heroIndex: heroIndex, skinArrayIndex: i, owned: newVal)
                                        }
                                    ))
                                    .labelsHidden()
                                    .tint(.purple)
                                    .disabled(isDefaultSkin)
                                }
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
        .sheet(item: $previewTarget) { target in
            SkinPortraitPreviewSheet(vm: vm, heroIndex: heroIndex, target: target)
                .presentationDetents([.large, .medium])
        }
    }
}

public struct SkillRatingBadge: View {
    public let rating: String

    public init(rating: String) {
        self.rating = rating
    }

    private var tint: Color {
        if rating == "EX" {
            return Color(red: 1.00, green: 0.08, blue: 0.58)
        }
        switch rating.first {
        case "S": return Color(red: 0.88, green: 0.64, blue: 0.05)
        case "A": return Color(red: 0.60, green: 0.28, blue: 0.78)
        case "B": return Color(red: 0.18, green: 0.54, blue: 0.78)
        case "C": return Color(red: 0.26, green: 0.64, blue: 0.30)
        case "D": return Color(red: 0.90, green: 0.20, blue: 0.20)
        default:  return .secondary
        }
    }

    public var body: some View {
        Text(rating)
            .font(.system(size: 11, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                Capsule()
                    .fill(tint.gradient)
            )
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6)
            )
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
