import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

public extension UTType {
    static let gamesave = UTType(filenameExtension: "gamesave", conformingTo: .data) ?? .data
}

public struct ChangeTimelineItem: Identifiable {
    public let id = UUID()
    public let category: String
    public let icon: String
    public let tint: Color
    public let title: String
    public let detail: String
}

public struct ExportHistoryRecord: Identifiable, Codable {
    public let id: UUID
    public let date: Date
    public let sourceFileName: String
    public let exportedFileName: String
    public let uid: String
    public let items: [String]
}

@MainActor
public final class EditorViewModel: ObservableObject {
    @Published public var session: LoadedSaveSession?
    @Published public var isBusy: Bool = false
    @Published public var busyMessage: String = ""

    // 一键预设（initialPresets 记录载入时的真实状态，避免已解锁项误算为待修改）
    @Published public var initialPresets = PresetOptions()
    @Published public var presets = PresetOptions()

    // 细调可编辑状态
    @Published public var heroes: [HeroModel] = []
    @Published public var pets: [String: Bool] = [:]
    @Published public var materials: [String: Int] = [:]
    @Published public var seeds: [String: Int] = [:]
    @Published public var blueprints: [String: Bool] = [:]
    @Published public var itemUnlock: [String] = []
    @Published public var plants: [PlantSlot] = []
    @Published public var roomLevels: [String: Int] = [:]
    @Published public var weaponUsedTimes: [String: Int] = [:]
    @Published public var weaponSkins: [WeaponSkinState] = []
    @Published public var seasonCoin: Int = 0

    // 导出、日志与历史时间线
    @Published public var logs: [String] = []
    @Published public var alertTitle: String = ""
    @Published public var alertMessage: String = ""
    @Published public var showAlert: Bool = false

    @Published public var exportFileURL: URL?
    @Published public var exportFileName: String = ""
    @Published public var localFiles: [URL] = []
    @Published public var exportHistory: [ExportHistoryRecord] = []

    private static let historyStorageKey = "sk_editor_export_history_v1"

    public init() {
        refreshLocalFiles()
        loadExportHistory()
    }

    public func openFilePicker() {
        NativeDocumentPresenter.shared.presentOpenPicker { [weak self] url in
            self?.loadFromURL(url)
        }
    }

    public func shareLastExport() {
        guard let url = exportFileURL else { return }
        NativeDocumentPresenter.shared.presentShareSheet(fileURL: url)
    }

    public func refreshLocalFiles() {
        guard let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let items = (try? FileManager.default.contentsOfDirectory(
            at: docs,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []
        localFiles = items
            .filter { $0.pathExtension.lowercased() == "gamesave" }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }
    }

    public func loadFromURL(_ url: URL) {
        isBusy = true
        busyMessage = "正在解包并解密 \(url.lastPathComponent)…"
        Task {
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let data = try Data(contentsOf: url)
                let fileName = url.lastPathComponent
                let loaded = try await Task.detached(priority: .userInitiated) {
                    try GameSaveEngine.load(archiveData: data, fileName: fileName)
                }.value
                applyLoadedSession(loaded)
                refreshLocalFiles()
                hapticSuccess()
            } catch {
                presentError("载入失败", "\(url.lastPathComponent)\n\n\(error.localizedDescription)")
            }
            isBusy = false
            busyMessage = ""
        }
    }

    private func applyLoadedSession(_ s: LoadedSaveSession) {
        session = s
        let initP = GameSaveEngine.initialPresets(for: s)
        initialPresets = initP
        var curP = initP
        // 若存档包内含明显广告缓存（≥ 1 MB），默认勾选「导出时清理广告缓存瘦身」
        curP.slimAdCaches = (s.cacheBytes >= 1_048_576)
        presets = curP
        heroes = s.heroes
        pets = s.pets
        materials = s.materials
        seeds = s.seeds
        blueprints = s.blueprints
        itemUnlock = s.itemUnlock
        plants = s.plants
        roomLevels = s.roomLevels
        weaponUsedTimes = s.weaponUsedTimes
        weaponSkins = s.weaponSkins
        seasonCoin = s.seasonCoin

        let ownedWS = s.weaponSkins.reduce(0) { $0 + $1.unlockedSkins.count }
        let totalWS = s.weaponSkins.reduce(0) { $0 + $1.availableSkins.count }
        var lines: [String] = [
            "已载入：\(s.fileName)",
            "账号 UID：\(s.displayUID) · 格式：\(s.useRijNew ? "新版 .data.new" : "旧版 .data")",
            "角色 \(s.heroes.count) · 宠物 \(s.pets.count) · 材料 \(s.materials.count) · 蓝图 \(s.blueprints.count) · 武器 \(s.weaponUsedTimes.count) · 武器皮肤 \(ownedWS)/\(totalWS)",
        ]
        if s.seasonLoaded {
            lines.append("赛季币：\(s.seasonCoin)")
        }
        if s.battlePass.loaded, let sid = s.battlePass.latestSeason {
            lines.append("训练补给：第\(sid)期 · Lv.\(s.battlePass.latestLevel) · \(s.battlePass.latestHasBuy ? "已开通" : "未开通")")
        }
        logs = lines
    }

    public func resetEdits() {
        guard let s = session else { return }
        applyLoadedSession(s)
        hapticLight()
    }

    // MARK: - 角色、默认技能 & 默认皮肤联动规则
    // 1. 拥有角色默认拥有 1 技能（Key=0）和默认皮肤（Key=0），且等级至少为 1；
    // 2. 未解锁角色时不可开启技能，默认皮肤也随角色保持未解锁。

    public func setHeroUnlocked(heroIndex: Int, unlocked: Bool) {
        guard heroes.indices.contains(heroIndex) else { return }
        heroes[heroIndex].unlocked = unlocked
        if unlocked {
            if heroes[heroIndex].level < 1 {
                heroes[heroIndex].level = 1
            }
            if let firstSkill = heroes[heroIndex].skills.firstIndex(where: { $0.key == 0 }) {
                heroes[heroIndex].skills[firstSkill].unlocked = true
            }
            if let defaultSkin = heroes[heroIndex].skins.firstIndex(where: { $0.key == 0 }) {
                heroes[heroIndex].skins[defaultSkin].owned = true
            }
        } else {
            for i in heroes[heroIndex].skills.indices {
                heroes[heroIndex].skills[i].unlocked = false
            }
            if let defaultSkin = heroes[heroIndex].skins.firstIndex(where: { $0.key == 0 }) {
                heroes[heroIndex].skins[defaultSkin].owned = false
            }
        }
        hapticLight()
    }

    public func setHeroSkill(heroIndex: Int, skillArrayIndex: Int, unlocked: Bool) {
        guard heroes.indices.contains(heroIndex),
              heroes[heroIndex].skills.indices.contains(skillArrayIndex) else { return }
        // 必须先拥有角色
        guard heroes[heroIndex].unlocked else { return }
        // 已解锁角色默认自带 1 技能（Key == 0），不允许单独关闭
        if heroes[heroIndex].skills[skillArrayIndex].key == 0 && !unlocked {
            return
        }
        heroes[heroIndex].skills[skillArrayIndex].unlocked = unlocked
        hapticLight()
    }

    public func setAllHeroSkills(heroIndex: Int, unlocked: Bool) {
        guard heroes.indices.contains(heroIndex), heroes[heroIndex].unlocked else { return }
        for i in heroes[heroIndex].skills.indices {
            if heroes[heroIndex].skills[i].key == 0 {
                heroes[heroIndex].skills[i].unlocked = true
            } else {
                heroes[heroIndex].skills[i].unlocked = unlocked
            }
        }
        hapticLight()
    }

    public func setHeroSkin(heroIndex: Int, skinArrayIndex: Int, owned: Bool) {
        guard heroes.indices.contains(heroIndex),
              heroes[heroIndex].skins.indices.contains(skinArrayIndex) else { return }
        // 默认皮肤（Key == 0）随角色解锁状态联动，不可单独手动开关
        if heroes[heroIndex].skins[skinArrayIndex].key == 0 {
            return
        }
        heroes[heroIndex].skins[skinArrayIndex].owned = owned
        hapticLight()
    }

    public func setAllHeroSkins(heroIndex: Int, owned: Bool) {
        guard heroes.indices.contains(heroIndex) else { return }
        let heroUnlocked = heroes[heroIndex].unlocked
        for i in heroes[heroIndex].skins.indices {
            if heroes[heroIndex].skins[i].key == 0 {
                heroes[heroIndex].skins[i].owned = heroUnlocked
            } else {
                heroes[heroIndex].skins[i].owned = owned
            }
        }
        hapticLight()
    }

    /// 工作台「花圃槽位 3~7」开关与花圃页 `itemUnlock` 双向同步。
    public func setPlantPotsPreset(_ enabled: Bool) {
        presets.plantPots = enabled
        if enabled {
            for n in GameSaveEngine.plantPotSlots {
                let key = "plant_pot\(n)"
                if !itemUnlock.contains(key) {
                    itemUnlock.append(key)
                }
            }
        } else {
            let potSet = Set(GameSaveEngine.plantPotSlots.map { "plant_pot\($0)" })
            itemUnlock.removeAll { potSet.contains($0) }
        }
        hapticLight()
    }

    public func setSinglePlantPot(_ potNum: Int, unlocked: Bool) {
        let key = "plant_pot\(potNum)"
        if unlocked {
            if !itemUnlock.contains(key) { itemUnlock.append(key) }
        } else {
            itemUnlock.removeAll { $0 == key }
        }
        presets.plantPots = GameSaveEngine.plantPotSlots.allSatisfy { itemUnlock.contains("plant_pot\($0)") }
    }

    public func fillGardenMaterials99999() {
        for key in ChineseCatalog.gardenMaterialKeys {
            materials[key] = GameSaveEngine.maxQuantity
        }
        hapticSuccess()
    }

    public func setAllPets(_ unlocked: Bool) {
        for k in pets.keys {
            pets[k] = unlocked
        }
        hapticLight()
    }

    // MARK: - 武器皮肤单项开关、装备切换与批量解锁

    public func setWeaponSkinUnlocked(weaponKey: String, skinID: String, unlocked: Bool) {
        guard let idx = weaponSkins.firstIndex(where: { $0.weaponKey == weaponKey }) else { return }
        var list = weaponSkins[idx].unlockedSkins
        if unlocked {
            if !list.contains(skinID) {
                list.append(skinID)
            }
        } else {
            list.removeAll { $0 == skinID }
            if let sNum = ChineseCatalog.shared.weaponSkinIndex(from: skinID),
               weaponSkins[idx].currentSkinIndex == sNum {
                weaponSkins[idx].currentSkinIndex = 0
            }
        }
        weaponSkins[idx].unlockedSkins = list
        hapticLight()
    }

    public func setWeaponCurrentSkin(weaponKey: String, skinIndex: Int) {
        guard let idx = weaponSkins.firstIndex(where: { $0.weaponKey == weaponKey }) else { return }
        if skinIndex > 0 {
            let sid = "\(weaponKey)_s_\(skinIndex)"
            if !weaponSkins[idx].unlockedSkins.contains(sid) {
                weaponSkins[idx].unlockedSkins.append(sid)
            }
        }
        weaponSkins[idx].currentSkinIndex = max(0, skinIndex)
        hapticLight()
    }

    public func setAllWeaponSkins(_ unlocked: Bool) {
        for i in weaponSkins.indices {
            if unlocked {
                var set = Set(weaponSkins[i].unlockedSkins)
                for sid in weaponSkins[i].availableSkins where !set.contains(sid) {
                    weaponSkins[i].unlockedSkins.append(sid)
                    set.insert(sid)
                }
            } else {
                weaponSkins[i].unlockedSkins = []
                weaponSkins[i].currentSkinIndex = 0
            }
        }
        hapticLight()
    }

    // MARK: - 本次修改内容实时时间线明细

    public func buildPendingChangeItems() -> [ChangeTimelineItem] {
        guard let s = session else { return [] }
        let cat = ChineseCatalog.shared
        var items: [ChangeTimelineItem] = []

        // 0. 广告缓存瘦身
        if presets.slimAdCaches && s.cacheFileCount > 0 {
            let sizeStr = ByteCountFormatter.string(fromByteCount: s.cacheBytes, countStyle: .file)
            items.append(ChangeTimelineItem(
                category: "瘦身",
                icon: "sparkles.rectangle.stack.fill",
                tint: .teal,
                title: "清理广告视频缓存与 tmp 临时文件",
                detail: "移除 \(s.cacheFileCount) 个缓存文件，预计释放 \(sizeStr)"
            ))
        }

        if s.seasonLoaded && seasonCoin != s.seasonCoin {
            items.append(ChangeTimelineItem(
                category: "赛季币",
                icon: "dollarsign.circle.fill",
                tint: GlassPalette.warmAmber,
                title: "修改赛季币",
                detail: "\(s.seasonCoin) → \(seasonCoin)（自动同步累计获取）"
            ))
        }

        // 1. 战令
        if presets.unlockBattlePass != initialPresets.unlockBattlePass {
            let sidText = s.battlePass.latestSeason.map { "第\($0)期" } ?? "当前期"
            items.append(ChangeTimelineItem(
                category: "训练补给",
                icon: "crown.fill",
                tint: GlassPalette.warmAmber,
                title: presets.unlockBattlePass ? "开通高级训练补给（\(sidText)）" : "关闭高级训练补给（\(sidText)）",
                detail: "bp_data · hasBuy → \(presets.unlockBattlePass ? "true" : "false")"
            ))
        }

        // 2. 一键角色 / 细调角色与技能
        if presets.allCharacters && !initialPresets.allCharacters {
            items.append(ChangeTimelineItem(
                category: "角色与技能",
                icon: "person.3.fill",
                tint: GlassPalette.accent,
                title: "一键全角色解锁 + 全技能 + 等级≥\(presets.targetLevel)",
                detail: "覆盖全部 \(heroes.count) 名角色"
            ))
        } else {
            let origMap = Dictionary(uniqueKeysWithValues: s.heroes.map { ($0.name, $0) })
            for h in heroes {
                guard let o = origMap[h.name] else { continue }
                let hName = cat.heroName(h.name)
                var parts: [String] = []
                if h.unlocked != o.unlocked {
                    parts.append(h.unlocked ? "解锁角色" : "取消解锁")
                }
                if h.level != o.level {
                    parts.append("等级 \(o.level) → \(h.level)")
                }
                let os = Dictionary(uniqueKeysWithValues: o.skills.map { ($0.key, $0.unlocked) })
                for sk in h.skills where sk.unlocked != (os[sk.key] ?? false) {
                    let sName = cat.skillName(hero: h.name, index: sk.key)
                    parts.append("\(sk.unlocked ? "解锁" : "关闭")\(sk.key + 1)技能「\(sName)」")
                }
                if !parts.isEmpty {
                    items.append(ChangeTimelineItem(
                        category: "角色与技能",
                        icon: "bolt.fill",
                        tint: GlassPalette.accent,
                        title: hName,
                        detail: parts.joined(separator: " · ")
                    ))
                }
            }
        }

        // 3. 皮肤
        if presets.allSkins && !initialPresets.allSkins {
            items.append(ChangeTimelineItem(
                category: "皮肤",
                icon: "sparkles",
                tint: .purple,
                title: "一键解锁全部皮肤",
                detail: "全部角色已有皮肤槽位"
            ))
        } else {
            let origMap = Dictionary(uniqueKeysWithValues: s.heroes.map { ($0.name, $0) })
            for h in heroes {
                guard let o = origMap[h.name] else { continue }
                let os = Dictionary(uniqueKeysWithValues: o.skins.map { ($0.key, $0.owned) })
                let added = h.skins.filter { $0.owned && !(os[$0.key] ?? false) }
                let removed = h.skins.filter { !$0.owned && (os[$0.key] ?? false) }
                if !added.isEmpty || !removed.isEmpty {
                    var segs: [String] = []
                    if !added.isEmpty {
                        let names = added.prefix(3).map { cat.skinName(hero: h.name, index: $0.key) }.joined(separator: "、")
                        segs.append("新增 \(names)\(added.count > 3 ? " 等\(added.count)款" : "")")
                    }
                    if !removed.isEmpty {
                        segs.append("取消 \(removed.count) 款")
                    }
                    items.append(ChangeTimelineItem(
                        category: "皮肤",
                        icon: "sparkles",
                        tint: .purple,
                        title: "\(cat.heroName(h.name)) 皮肤",
                        detail: segs.joined(separator: " · ")
                    ))
                }
            }
        }

        // 4. 宠物
        if presets.allPets && !initialPresets.allPets {
            items.append(ChangeTimelineItem(
                category: "宠物",
                icon: "pawprint.fill",
                tint: GlassPalette.okGreen,
                title: "一键解锁全部宠物",
                detail: "共 \(pets.count) 只宠物"
            ))
        } else {
            let addedPets = pets.filter { $0.value && !(s.pets[$0.key] ?? false) }.map { cat.petName($0.key) }.sorted()
            let removedPets = pets.filter { !$0.value && (s.pets[$0.key] ?? false) }.map { cat.petName($0.key) }.sorted()
            if !addedPets.isEmpty {
                items.append(ChangeTimelineItem(
                    category: "宠物",
                    icon: "pawprint.fill",
                    tint: GlassPalette.okGreen,
                    title: "新增宠物 \(addedPets.count) 只",
                    detail: addedPets.prefix(5).joined(separator: "、") + (addedPets.count > 5 ? " 等" : "")
                ))
            }
            if !removedPets.isEmpty {
                items.append(ChangeTimelineItem(
                    category: "宠物",
                    icon: "pawprint",
                    tint: .secondary,
                    title: "取消宠物 \(removedPets.count) 只",
                    detail: removedPets.prefix(5).joined(separator: "、") + (removedPets.count > 5 ? " 等" : "")
                ))
            }
        }

        // 5. 材料 / 种子 / 蓝图
        for (k, v) in materials.sorted(by: { $0.key < $1.key }) where s.materials[k] != v {
            let old = s.materials[k] ?? 0
            items.append(ChangeTimelineItem(
                category: "材料",
                icon: "shippingbox.fill",
                tint: .blue,
                title: cat.entityName(k),
                detail: "\(old) → \(v)"
            ))
        }
        for (k, v) in seeds.sorted(by: { $0.key < $1.key }) where s.seeds[k] != v {
            let old = s.seeds[k] ?? 0
            items.append(ChangeTimelineItem(
                category: "种子",
                icon: "leaf.circle.fill",
                tint: .green,
                title: cat.entityName(k),
                detail: "\(old) → \(v)"
            ))
        }
        let addedBps = blueprints.filter { $0.value && !(s.blueprints[$0.key] ?? false) }.map { cat.entityName($0.key) }.sorted()
        let removedBps = blueprints.filter { !$0.value && (s.blueprints[$0.key] ?? false) }.map { cat.entityName($0.key) }.sorted()
        if !addedBps.isEmpty {
            items.append(ChangeTimelineItem(
                category: "蓝图",
                icon: "doc.text.fill",
                tint: .indigo,
                title: "解锁蓝图 \(addedBps.count) 项",
                detail: addedBps.prefix(4).joined(separator: "、") + (addedBps.count > 4 ? " 等" : "")
            ))
        }
        if !removedBps.isEmpty {
            items.append(ChangeTimelineItem(
                category: "蓝图",
                icon: "doc.text",
                tint: .secondary,
                title: "取消蓝图 \(removedBps.count) 项",
                detail: removedBps.prefix(4).joined(separator: "、") + (removedBps.count > 4 ? " 等" : "")
            ))
        }

        // 6. 武器 & 武器皮肤
        if presets.weaponForgePlus8 {
            items.append(ChangeTimelineItem(
                category: "武器",
                icon: "hammer.fill",
                tint: .orange,
                title: "全部已有武器获取次数 +8",
                detail: "共 \(weaponUsedTimes.count) 把武器"
            ))
        }
        for (k, v) in weaponUsedTimes.sorted(by: { $0.key < $1.key }) where s.weaponUsedTimes[k] != v {
            let old = s.weaponUsedTimes[k] ?? 0
            items.append(ChangeTimelineItem(
                category: "武器",
                icon: "flame.fill",
                tint: .orange,
                title: cat.entityName(k),
                detail: "获取次数 \(old) → \(v)"
            ))
        }
        if presets.allWeaponSkins && !initialPresets.allWeaponSkins {
            let totalSkins = weaponSkins.reduce(0) { $0 + $1.availableSkins.count }
            items.append(ChangeTimelineItem(
                category: "武器皮肤",
                icon: "paintbrush.fill",
                tint: .pink,
                title: "一键解锁全武器皮肤",
                detail: "共 \(weaponSkins.count) 把武器 · \(totalSkins) 款皮肤"
            ))
        } else {
            let origWSMap = Dictionary(uniqueKeysWithValues: s.weaponSkins.map { ($0.weaponKey, $0) })
            var addedCount = 0
            var removedCount = 0
            var equippedChanged = 0
            var sampleNames: [String] = []
            for ws in weaponSkins {
                guard let orig = origWSMap[ws.weaponKey] else { continue }
                let curSet = Set(ws.unlockedSkins)
                let origSet = Set(orig.unlockedSkins)
                let addN = curSet.subtracting(origSet).count
                let remN = origSet.subtracting(curSet).count
                let eqChanged = (ws.currentSkinIndex != orig.currentSkinIndex)
                if addN > 0 || remN > 0 || eqChanged {
                    addedCount += addN
                    removedCount += remN
                    if eqChanged { equippedChanged += 1 }
                    if sampleNames.count < 4 {
                        sampleNames.append(cat.entityName(ws.weaponKey))
                    }
                }
            }
            if addedCount > 0 || removedCount > 0 || equippedChanged > 0 {
                var segs: [String] = []
                if addedCount > 0 { segs.append("新增 \(addedCount) 款") }
                if removedCount > 0 { segs.append("取消 \(removedCount) 款") }
                if equippedChanged > 0 { segs.append("切换装备 \(equippedChanged) 把") }
                let detail = sampleNames.joined(separator: "、") + "（\(segs.joined(separator: " · "))）"
                items.append(ChangeTimelineItem(
                    category: "武器皮肤",
                    icon: "paintbrush.fill",
                    tint: .pink,
                    title: "武器皮肤调整",
                    detail: detail
                ))
            }
        }

        // 7. 花圃盆位 / 植物 / 客厅
        let origSet = Set(s.itemUnlock)
        let curSet = Set(itemUnlock)
        let addedUnlock = curSet.subtracting(origSet).map { cat.entityName($0) }.sorted()
        let removedUnlock = origSet.subtracting(curSet).map { cat.entityName($0) }.sorted()
        if !addedUnlock.isEmpty {
            items.append(ChangeTimelineItem(
                category: "花圃",
                icon: "square.grid.2x2.fill",
                tint: .green,
                title: "新增盆位/解锁项（\(addedUnlock.count) 项）",
                detail: addedUnlock.joined(separator: "、")
            ))
        }
        if !removedUnlock.isEmpty {
            items.append(ChangeTimelineItem(
                category: "花圃",
                icon: "square.grid.2x2",
                tint: .secondary,
                title: "移除盆位/解锁项（\(removedUnlock.count) 项）",
                detail: removedUnlock.joined(separator: "、")
            ))
        }
        for (cur, orig) in zip(plants, s.plants) {
            if cur.plantName != orig.plantName || cur.state != orig.state || cur.watered != orig.watered || cur.fertilized != orig.fertilized {
                let name = cur.plantName.isEmpty ? "清空槽位" : cat.entityName(cur.plantName)
                items.append(ChangeTimelineItem(
                    category: "花圃",
                    icon: "leaf.fill",
                    tint: GlassPalette.okGreen,
                    title: "花圃槽位 \(cur.index) → \(name)",
                    detail: cur.plantName.isEmpty ? "已清空" : "阶段 \(cur.state) · \(cur.watered ? "已浇水" : "未浇水") · \(cur.fertilized ? "已施肥" : "未施肥")"
                ))
            }
        }
        for (k, v) in roomLevels.sorted(by: { $0.key < $1.key }) where s.roomLevels[k] != v {
            let old = s.roomLevels[k] ?? 0
            items.append(ChangeTimelineItem(
                category: "客厅",
                icon: "house.fill",
                tint: GlassPalette.accent,
                title: cat.entityName(k),
                detail: "Lv.\(old) → Lv.\(v)"
            ))
        }

        return items
    }

    public func pendingChangeCount() -> Int {
        buildPendingChangeItems().count
    }

    // MARK: - 导出并记录到时间线历史

    public func exportPatchedSave() {
        guard let s = session else {
            presentError("未载入存档", "请先选择一个 .gamesave 存档包")
            return
        }
        let timelineSummary = buildPendingChangeItems().map { "[\($0.category)] \($0.title)：\($0.detail)" }
        guard !timelineSummary.isEmpty else {
            presentError("暂无修改", "请先修改至少一项内容再导出")
            return
        }

        isBusy = true
        busyMessage = "正在写入并重新校验 .gamesave…"
        let p = presets
        let initP = initialPresets
        let h = heroes
        let pe = pets
        let m = materials
        let sd = seeds
        let bp = blueprints
        let iu = itemUnlock
        let pl = plants
        let rl = roomLevels
        let wu = weaponUsedTimes
        let ws = weaponSkins
        let sc: Int? = s.seasonLoaded ? seasonCoin : nil

        Task {
            do {
                let output = try await Task.detached(priority: .userInitiated) {
                    try GameSaveEngine.applyAndExport(
                        session: s,
                        presets: p,
                        initialPresets: initP,
                        editedHeroes: h,
                        editedPets: pe,
                        editedMaterials: m,
                        editedSeeds: sd,
                        editedBlueprints: bp,
                        editedItemUnlock: iu,
                        editedPlants: pl,
                        editedRoomLevels: rl,
                        editedWeaponUsed: wu,
                        editedWeaponSkins: ws,
                        editedSeasonCoin: sc
                    )
                }.value

                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let destURL = docs.appendingPathComponent(output.suggestedFileName)
                try output.data.write(to: destURL, options: .atomic)
                refreshLocalFiles()

                // 写入历史时间线
                let rec = ExportHistoryRecord(
                    id: UUID(),
                    date: Date(),
                    sourceFileName: s.fileName,
                    exportedFileName: output.suggestedFileName,
                    uid: s.displayUID,
                    items: timelineSummary
                )
                exportHistory.insert(rec, at: 0)
                if exportHistory.count > 30 {
                    exportHistory = Array(exportHistory.prefix(30))
                }
                saveExportHistory()

                logs.append(contentsOf: ["", "--- 导出完成 ---"] + output.logLines)
                exportFileURL = destURL
                exportFileName = output.suggestedFileName
                isBusy = false
                busyMessage = ""
                hapticSuccess()

                // 直接弹出原生导出面板
                NativeDocumentPresenter.shared.presentExportPicker(fileURL: destURL) { [weak self] savedURL in
                    guard let self else { return }
                    if let saved = savedURL {
                        self.presentInfo(
                            "导出成功",
                            "已保存至：\(saved.lastPathComponent)\n（同时已在「我的 iPhone → 元气改档」留存副本）\n\n可直接回到元气骑士，用存档工具导入该 .gamesave 包（建议先断网进游戏核对）。"
                        )
                    }
                }
                return
            } catch {
                presentError("导出失败", error.localizedDescription)
            }
            isBusy = false
            busyMessage = ""
        }
    }

    public func clearExportHistory() {
        exportHistory.removeAll()
        saveExportHistory()
        hapticLight()
    }

    private func loadExportHistory() {
        guard let data = UserDefaults.standard.data(forKey: Self.historyStorageKey),
              let decoded = try? JSONDecoder().decode([ExportHistoryRecord].self, from: data) else {
            return
        }
        exportHistory = decoded
    }

    private func saveExportHistory() {
        if let encoded = try? JSONEncoder().encode(exportHistory) {
            UserDefaults.standard.set(encoded, forKey: Self.historyStorageKey)
        }
    }

    public func presentInfo(_ title: String, _ message: String) {
        alertTitle = title
        alertMessage = message
        showAlert = true
    }

    public func presentError(_ title: String, _ message: String) {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        alertTitle = title
        alertMessage = message
        showAlert = true
    }

    public func hapticSuccess() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    public func hapticLight() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
