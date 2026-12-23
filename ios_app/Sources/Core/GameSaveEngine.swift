import Foundation
import CryptoKit

public enum GameSaveError: LocalizedError {
    case missingManifest
    case missingArchive(String)
    case missingFile(String)
    case uidNotFound
    case plistFailed(String)
    case verificationFailed(Int)

    public var errorDescription: String? {
        switch self {
        case .missingManifest: return "不是有效的 .gamesave 存档包（缺少 manifest.json）"
        case .missingArchive(let n): return "存档包内缺少 \(n)"
        case .missingFile(let n): return "存档包内缺少核心文件：\(n)"
        case .uidNotFound: return "无法从配置表或文件名识别账号 UID"
        case .plistFailed(let msg): return "配置表(plist)解析失败：\(msg)"
        case .verificationFailed(let n): return "写出后回读校验失败（\(n) 个文件不一致）"
        }
    }
}

public struct SkillEntry: Identifiable, Hashable {
    public let key: Int
    public var unlocked: Bool
    public var id: Int { key }
}

public struct SkinEntry: Identifiable, Hashable {
    public let key: Int
    public var owned: Bool
    public var id: Int { key }
}

public struct HeroModel: Identifiable {
    public let name: String
    public var unlocked: Bool
    public var level: Int
    public var skills: [SkillEntry]
    public var skins: [SkinEntry]
    public var id: String { name }
}

public struct PlantSlot: Identifiable {
    public let index: Int
    public var plantName: String
    public var state: Int
    public var watered: Bool
    public var fertilized: Bool
    public var id: Int { index }
}

public struct BattlePassInfo {
    public let loaded: Bool
    public let latestSeason: Int?
    public let latestLevel: Int
    public let latestHasBuy: Bool
}

public struct WeaponSkinState: Identifiable, Hashable {
    public let weaponKey: String
    public var level: Int
    public var currentSkinIndex: Int
    public var unlockedSkins: [String]
    public var availableSkins: [String]
    public var id: String { weaponKey }
}

public struct PresetOptions {
    public var allCharacters: Bool = false
    public var targetLevel: Int = 7
    public var allSkins: Bool = false
    public var allWeaponSkins: Bool = false
    public var allPets: Bool = false
    public var plantPots: Bool = false
    public var weaponForgePlus8: Bool = false
    public var unlockBattlePass: Bool = false
    public var slimAdCaches: Bool = false

    public var anyPreset: Bool {
        allCharacters || allSkins || allWeaponSkins || allPets || plantPots || weaponForgePlus8 || unlockBattlePass || slimAdCaches
    }
}

public struct LoadedSaveSession {
    public let fileName: String
    public let rawArchiveData: Data
    /// 实际用于分片文件名与 plist 键名的前缀（手机号账号为数字 UID，Apple 登录为 000xxx... 字符串）
    public let uid: String
    /// 凉屋数字账号 ID（如 237179575；无法区分时与 uid 相同）
    public let chillyUid: String
    public let cloudSaveId: String

    public var isAppleLogin: Bool {
        uid != chillyUid && uid.contains(".")
    }

    public var displayUID: String {
        isAppleLogin ? "\(chillyUid) (Apple)" : chillyUid
    }
    public let useRijNew: Bool
    public let gemsGame: Int?
    public let gemsPlist: Int?
    public let plistRelPath: String
    public let cacheBytes: Int64
    public let cacheFileCount: Int

    // 原始解密字典（导出时在此基础上打补丁，绝不破坏未改字段）
    public let gameDict: [String: Any]
    public let plistDict: [String: Any]
    public let itemDict: [String: Any]?
    public let bpDict: [String: Any]?
    public let statDict: [String: Any]?
    public let weaponEvoDict: [String: Any]?
    public let seasonDict: [String: Any]?

    public let itemSourceName: String?
    public let bpSourceName: String?
    public let statSourceName: String?
    public let weaponEvoSourceName: String?
    public let seasonSourceName: String?
    public let inner1Names: Set<String>

    // UI 可编辑初始状态
    public let heroes: [HeroModel]
    public let pets: [String: Bool]
    public let materials: [String: Int]
    public let seeds: [String: Int]
    public let blueprints: [String: Bool]
    public let blueprintsUseInt: Bool
    public let itemUnlock: [String]
    public let plants: [PlantSlot]
    public let roomLevels: [String: Int]
    public let weaponUsedTimes: [String: Int]
    public let weaponSkins: [WeaponSkinState]
    public let seasonCoin: Int
    public let battlePass: BattlePassInfo

    public var seasonLoaded: Bool {
        seasonDict != nil
    }
}

public struct PatchOutput {
    public let suggestedFileName: String
    public let data: Data
    public let changedFiles: [String]
    public let logLines: [String]
}

public enum GameSaveEngine {
    public static let canonicalPetOrder: [String] = [
        "Cat", "Dog", "Pig", "Slime", "Robot", "Panda", "Rabbit", "CanPig",
        "TapTap", "Pet4399", "Gugu", "Owl", "Seal", "Bug", "Bat", "Hippo",
        "Tengo", "Hide", "Pug", "Corgi", "Cat1", "Cat2", "Rabbit1", "Pig1",
        "LiangSir", "Blagny", "Tortoise", "Serenade", "Dog1", "Cat3", "Cat4",
        "Dog2", "Dog3", "dragon", "Cat5", "Cat6", "TenOff", "RushDuck",
        "SacaSaca", "Cat7", "Hammer", "Zongzi", "JiaoDirector", "FeatureBug",
        "CoinPig", "FireCat", "MiniSlime", "ZongziBro", "Mahhmot", "Capybara",
        "ShanghaiTower", "TrainerRobot", "FireSnowman", "ChillyGo", "Nian",
        "CatMecha", "EscapeMonkey", "FishChipKing", "MuscleReindeer",
    ]

    public static let defaultRoomKeys: [String] = ["Chest", "Safe", "Book", "Planet", "CatFood"]
    public static let plantPotSlots: [Int] = [3, 4, 5, 6, 7]
    public static let maxQuantity: Int = 99_999
    public static let maxSeasonCoin: Int = 999_999

    public static func isEncodedQuantity(_ v: Int) -> Bool {
        v >= 9_990 && v <= 10_020
    }

    public static func isWeaponID(_ key: String) -> Bool {
        key.hasPrefix("weapon_") && !key.hasSuffix("_desc")
    }

    // MARK: - Load .gamesave

    public static func load(
        archiveData: Data,
        fileName: String,
        weaponSkinsCatalog: [String: [String]] = ChineseCatalog.shared.weaponSkins
    ) throws -> LoadedSaveSession {
        let outer = try ZipReader(data: archiveData)
        guard outer.contains("manifest.json") else {
            throw GameSaveError.missingManifest
        }
        guard outer.contains("1.zip") else {
            throw GameSaveError.missingArchive("1.zip")
        }
        guard outer.contains("2.zip") else {
            throw GameSaveError.missingArchive("2.zip")
        }

        let inner1 = try ZipReader(data: try outer.read("1.zip"))
        let inner2 = try ZipReader(data: try outer.read("2.zip"))
        let inner1Names = Set(inner1.entries.map(\.name))

        // 1. PList
        guard let plistEntry = inner2.entries.first(where: {
            $0.name.lowercased().hasSuffix("com.chillyroom.dungeonshooter.plist")
        }) ?? inner2.entries.first(where: {
            $0.name.hasPrefix("Preferences/") && $0.name.lowercased().hasSuffix(".plist") && $0.name.lowercased().contains("dungeonshooter")
        }) else {
            throw GameSaveError.missingFile("com.ChillyRoom.DungeonShooter.plist")
        }
        let plistRaw = try inner2.read(plistEntry)
        var fmt = PropertyListSerialization.PropertyListFormat.binary
        let plistAny: Any
        do {
            plistAny = try PropertyListSerialization.propertyList(from: plistRaw, options: [], format: &fmt)
        } catch {
            throw GameSaveError.plistFailed(error.localizedDescription)
        }
        guard let plistDict = plistAny as? [String: Any] else {
            throw GameSaveError.plistFailed("顶层不是字典")
        }

        // 2. game.data
        guard inner1.contains("game.data") else {
            throw GameSaveError.missingFile("game.data")
        }
        let gameDict = try SaveCrypto.decryptGameData(try inner1.read("game.data"))

        // 3. UID (兼容手机号数字 UID 与 Apple 登录前缀) & OpenRijTest
        let (uid, chillyUid) = try detectAccountIDs(plist: plistDict, inner1Names: inner1Names)
        let cloudSaveId = (plistDict["\(uid)_cloudSaveId"] as? String)
            ?? (plistDict["cloudSaveId"] as? String)
            ?? (plistDict["cloud_save_id"] as? String)
            ?? ""
        let openRijVal = plistDict["OpenRijTest_\(uid)"] ?? plistDict["OpenRijTest_\(chillyUid)"]
        let useRijNew: Bool = {
            if let i = SaveCrypto.intValue(openRijVal), i == 1 { return true }
            if let b = SaveCrypto.boolValue(openRijVal), b { return true }
            return inner1Names.contains("item_data_\(uid)_.data.new")
        }()

        // 4. Shards (prefer .data.new when useRijNew)
        let (itemName, itemDict) = try loadShard(inner: inner1, dtype: "item_data", uid: uid, preferNew: useRijNew)
        let (bpName, bpDict) = try loadShard(inner: inner1, dtype: "bp_data", uid: uid, preferNew: useRijNew)
        let (statName, statDict) = try loadShard(inner: inner1, dtype: "statistic", uid: uid, preferNew: useRijNew)
        let (weaponEvoName, weaponEvoDict) = try loadShard(inner: inner1, dtype: "weapon_evolution_data", uid: uid, preferNew: useRijNew)
        let (seasonName, seasonDict) = try loadShard(inner: inner1, dtype: "season_data", uid: uid, preferNew: useRijNew)

        // 5. Build editable models
        let heroes = buildHeroes(gameDict: gameDict)
        let pets = buildPets(gameDict: gameDict)
        let materials = extractIntDict(itemDict?["materials"])
        let seeds = extractIntDict(itemDict?["seeds"])
        let (blueprints, bpUseInt) = extractBlueprints(itemDict?["blueprints"], isNew: itemName?.hasSuffix(".data.new") ?? useRijNew)
        let itemUnlock = (itemDict?["itemUnlock"] as? [Any])?.compactMap { $0 as? String } ?? []
        let plants = extractPlants(itemDict?["plants"])
        let roomLevels = extractRoomLevels(gameDict: gameDict)
        let weaponUsedTimes = extractWeaponUsedTimes(statDict: statDict)
        let weaponSkins = buildWeaponSkins(weaponEvoDict: weaponEvoDict, catalog: weaponSkinsCatalog)
        let seasonCoin = SaveCrypto.intValue(seasonDict?["coin"]) ?? 0
        let bpInfo = extractBattlePass(bpDict: bpDict)

        let gemsGame = SaveCrypto.intValue(gameDict["gems"])
        let gemsPlist = SaveCrypto.intValue(plistDict["\(uid)_gems"]) ?? SaveCrypto.intValue(plistDict["gems"])

        // 统计可安全清理的广告缓存与临时文件体积（2.zip 的 Caches/ 与 3.zip 全部）
        var cacheBytes: Int64 = 0
        var cacheFileCount = 0
        for e in inner2.entries where e.name.hasPrefix("Caches/") {
            cacheBytes += Int64(e.compressedSize)
            cacheFileCount += 1
        }
        if outer.contains("3.zip"), let inner3 = try? ZipReader(data: try outer.read("3.zip")) {
            for e in inner3.entries where !e.name.hasSuffix("/") {
                let isCleanable = e.name.hasPrefix("Cache/") || e.name.hasSuffix(".mp4") || e.name.hasSuffix(".tmp") || e.uncompressedSize >= 4096
                if isCleanable {
                    cacheBytes += Int64(e.compressedSize)
                    cacheFileCount += 1
                }
            }
        }

        return LoadedSaveSession(
            fileName: fileName,
            rawArchiveData: archiveData,
            uid: uid,
            chillyUid: chillyUid,
            cloudSaveId: cloudSaveId,
            useRijNew: useRijNew,
            gemsGame: gemsGame,
            gemsPlist: gemsPlist,
            plistRelPath: plistEntry.name,
            cacheBytes: cacheBytes,
            cacheFileCount: cacheFileCount,
            gameDict: gameDict,
            plistDict: plistDict,
            itemDict: itemDict,
            bpDict: bpDict,
            statDict: statDict,
            weaponEvoDict: weaponEvoDict,
            seasonDict: seasonDict,
            itemSourceName: itemName,
            bpSourceName: bpName,
            statSourceName: statName,
            weaponEvoSourceName: weaponEvoName,
            seasonSourceName: seasonName,
            inner1Names: inner1Names,
            heroes: heroes,
            pets: pets,
            materials: materials,
            seeds: seeds,
            blueprints: blueprints,
            blueprintsUseInt: bpUseInt,
            itemUnlock: itemUnlock,
            plants: plants,
            roomLevels: roomLevels,
            weaponUsedTimes: weaponUsedTimes,
            weaponSkins: weaponSkins,
            seasonCoin: seasonCoin,
            battlePass: bpInfo
        )
    }

    // MARK: - Apply & Package new .gamesave

    public static func initialPresets(for session: LoadedSaveSession) -> PresetOptions {
        var p = PresetOptions()
        p.unlockBattlePass = session.battlePass.loaded && session.battlePass.latestHasBuy
        p.plantPots = Self.plantPotSlots.allSatisfy { session.itemUnlock.contains("plant_pot\($0)") }
        p.allCharacters = !session.heroes.isEmpty && session.heroes.allSatisfy { $0.unlocked && $0.skills.allSatisfy(\.unlocked) }
        p.allSkins = !session.heroes.isEmpty && session.heroes.allSatisfy { $0.skins.allSatisfy(\.owned) }
        p.allWeaponSkins = !session.weaponSkins.isEmpty && session.weaponSkins.allSatisfy { ws in
            let owned = Set(ws.unlockedSkins)
            return ws.availableSkins.allSatisfy { owned.contains($0) }
        }
        p.allPets = !session.pets.isEmpty && session.pets.values.allSatisfy { $0 }
        p.weaponForgePlus8 = false
        return p
    }

    public static func applyAndExport(
        session: LoadedSaveSession,
        presets: PresetOptions,
        initialPresets: PresetOptions? = nil,
        editedHeroes: [HeroModel],
        editedPets: [String: Bool],
        editedMaterials: [String: Int],
        editedSeeds: [String: Int],
        editedBlueprints: [String: Bool],
        editedItemUnlock: [String],
        editedPlants: [PlantSlot],
        editedRoomLevels: [String: Int],
        editedWeaponUsed: [String: Int],
        editedWeaponSkins: [WeaponSkinState] = [],
        editedSeasonCoin: Int? = nil
    ) throws -> PatchOutput {
        let basePresets = initialPresets ?? Self.initialPresets(for: session)
        var game = session.gameDict
        var plist = session.plistDict
        var item = session.itemDict
        var bp = session.bpDict
        var stat = session.statDict
        var weaponEvo = session.weaponEvoDict
        var season = session.seasonDict

        var gameDirty = false
        var plistDirty = false
        var itemDirty = false
        var bpDirty = false
        var statDirty = false
        var weaponEvoDirty = false
        var seasonDirty = false
        var log: [String] = ["开始处理存档：\(session.fileName)（UID \(session.displayUID)）"]
        if session.isAppleLogin {
            log.append("  Apple 存档前缀：\(session.uid)")
        }

        let heroIndex = buildHeroIndexMap(gameDict: game)
        let petIndex = buildPetIndexMap(gameDict: game)
        let prefix = "\(session.uid)_"

        // 1. Characters / Skills
        let applyAllCharsPreset = presets.allCharacters && !basePresets.allCharacters
        if applyAllCharsPreset {
            var hu = (game["heroUnlock"] as? [String: Any]) ?? [:]
            var hl = (game["heroLevel"] as? [String: Any]) ?? [:]
            var hsu = (game["heroSkillUnlock"] as? [String: Any]) ?? [:]
            let lvl = max(1, min(15, presets.targetLevel))
            for h in hu.keys {
                hu[h] = true
                let curLvl = SaveCrypto.intValue(hl[h]) ?? 0
                if curLvl < lvl { hl[h] = lvl }
                if let cidx = heroIndex[h] {
                    plist["\(prefix)c\(cidx)_unlock"] = "True"
                    if (SaveCrypto.intValue(plist["\(prefix)c\(cidx)_level"]) ?? 0) < lvl {
                        plist["\(prefix)c\(cidx)_level"] = lvl
                    }
                }
            }
            for (h, rawList) in hsu {
                if var list = rawList as? [[String: Any]] {
                    for i in list.indices {
                        list[i]["Value"] = true
                        if let sk = SaveCrypto.intValue(list[i]["Key"]) {
                            plist["\(prefix)c_\(h)_skill_\(sk)_unlock"] = 1
                        }
                    }
                    hsu[h] = list
                }
            }
            game["heroUnlock"] = hu
            game["heroLevel"] = hl
            game["heroSkillUnlock"] = hsu
            gameDirty = true
            plistDirty = true
            log.append("✓ 一键全角色解锁 + 等级≥\(lvl) + 全技能")
        } else {
            // Selective hero / level / per-skill diff
            var hu = (game["heroUnlock"] as? [String: Any]) ?? [:]
            var hl = (game["heroLevel"] as? [String: Any]) ?? [:]
            var hsu = (game["heroSkillUnlock"] as? [String: Any]) ?? [:]
            let origByHero = Dictionary(uniqueKeysWithValues: session.heroes.map { ($0.name, $0) })
            var heroChanged = 0
            var skillChanged = 0

            for hero in editedHeroes {
                guard let orig = origByHero[hero.name] else { continue }
                if hero.unlocked != orig.unlocked {
                    hu[hero.name] = hero.unlocked
                    if let cidx = heroIndex[hero.name] {
                        plist["\(prefix)c\(cidx)_unlock"] = hero.unlocked ? "True" : "False"
                    }
                    gameDirty = true
                    plistDirty = true
                    heroChanged += 1
                }
                if hero.level != orig.level {
                    let clamped = max(0, min(15, hero.level))
                    hl[hero.name] = clamped
                    if let cidx = heroIndex[hero.name] {
                        plist["\(prefix)c\(cidx)_level"] = clamped
                    }
                    gameDirty = true
                    plistDirty = true
                    heroChanged += 1
                }
                let origSkills = Dictionary(uniqueKeysWithValues: orig.skills.map { ($0.key, $0.unlocked) })
                let changedSkills = hero.skills.filter { $0.unlocked != (origSkills[$0.key] ?? false) }
                if !changedSkills.isEmpty {
                    var list = (hsu[hero.name] as? [[String: Any]]) ?? []
                    for sk in changedSkills {
                        if let idx = list.firstIndex(where: { SaveCrypto.intValue($0["Key"]) == sk.key }) {
                            list[idx]["Value"] = sk.unlocked
                        } else {
                            list.append(["Key": sk.key, "Value": sk.unlocked])
                        }
                        plist["\(prefix)c_\(hero.name)_skill_\(sk.key)_unlock"] = sk.unlocked ? 1 : 0
                        skillChanged += 1
                    }
                    hsu[hero.name] = list
                    gameDirty = true
                    plistDirty = true
                }
            }
            if heroChanged > 0 || skillChanged > 0 {
                game["heroUnlock"] = hu
                game["heroLevel"] = hl
                game["heroSkillUnlock"] = hsu
                log.append("✓ 角色细调：角色/等级变更 \(heroChanged) 项，技能变更 \(skillChanged) 项")
            }
        }

        // 2. Skins
        if presets.allSkins && !basePresets.allSkins {
            var sl = (game["skinLock"] as? [String: Any]) ?? [:]
            for (h, rawList) in sl {
                if var list = rawList as? [[String: Any]] {
                    for i in list.indices {
                        list[i]["Value"] = 1
                        if let cidx = heroIndex[h], let sk = SaveCrypto.intValue(list[i]["Key"]) {
                            plist["\(prefix)c\(cidx)_skin\(sk)"] = 1
                        }
                    }
                    sl[h] = list
                }
            }
            game["skinLock"] = sl
            gameDirty = true
            plistDirty = true
            log.append("✓ 一键全皮肤解锁")
        } else {
            var sl = (game["skinLock"] as? [String: Any]) ?? [:]
            let origByHero = Dictionary(uniqueKeysWithValues: session.heroes.map { ($0.name, $0) })
            var skinChanged = 0
            for hero in editedHeroes {
                guard let orig = origByHero[hero.name] else { continue }
                let origSkins = Dictionary(uniqueKeysWithValues: orig.skins.map { ($0.key, $0.owned) })
                let diff = hero.skins.filter { $0.owned != (origSkins[$0.key] ?? false) }
                if !diff.isEmpty {
                    var list = (sl[hero.name] as? [[String: Any]]) ?? []
                    for sk in diff {
                        let v = sk.owned ? 1 : 0
                        if let idx = list.firstIndex(where: { SaveCrypto.intValue($0["Key"]) == sk.key }) {
                            list[idx]["Value"] = v
                        } else {
                            list.append(["Key": sk.key, "Value": v])
                        }
                        if let cidx = heroIndex[hero.name] {
                            plist["\(prefix)c\(cidx)_skin\(sk.key)"] = v
                        }
                        skinChanged += 1
                    }
                    sl[hero.name] = list
                    gameDirty = true
                    plistDirty = true
                }
            }
            if skinChanged > 0 {
                game["skinLock"] = sl
                log.append("✓ 皮肤细调：变更 \(skinChanged) 项")
            }
        }

        // 3. Pets
        if presets.allPets && !basePresets.allPets {
            var pu = (game["petUnlock"] as? [String: Any]) ?? [:]
            for p in pu.keys {
                pu[p] = true
                if let pidx = petIndex[p] {
                    plist["\(prefix)p\(pidx)_unlock"] = "True"
                }
            }
            game["petUnlock"] = pu
            gameDirty = true
            plistDirty = true
            log.append("✓ 一键全宠物解锁")
        } else {
            var pu = (game["petUnlock"] as? [String: Any]) ?? [:]
            var petChanged = 0
            for (p, want) in editedPets where session.pets[p] != want {
                pu[p] = want
                if let pidx = petIndex[p] {
                    plist["\(prefix)p\(pidx)_unlock"] = want ? "True" : "False"
                }
                petChanged += 1
            }
            if petChanged > 0 {
                game["petUnlock"] = pu
                gameDirty = true
                plistDirty = true
                log.append("✓ 宠物细调：变更 \(petChanged) 项")
            }
        }

        // 4. Room levels
        var rl = (game["roomObjectLevel"] as? [String: Any]) ?? [:]
        var roomChanged = 0
        for (k, v) in editedRoomLevels where session.roomLevels[k] != v {
            rl[k] = max(0, min(5, v))
            roomChanged += 1
        }
        if roomChanged > 0 {
            game["roomObjectLevel"] = rl
            gameDirty = true
            log.append("✓ 客厅设施等级：变更 \(roomChanged) 项")
        }

        // 5. Item data (materials, seeds, blueprints, itemUnlock, plants)
        if var it = item {
            // Materials
            var mats = (it["materials"] as? [String: Any]) ?? [:]
            var matChanged = 0
            for (k, v) in editedMaterials where session.materials[k] != v {
                mats[k] = max(0, min(maxQuantity, v))
                matChanged += 1
            }
            if matChanged > 0 {
                it["materials"] = mats
                itemDirty = true
                log.append("✓ 材料修改：\(matChanged) 项")
            }

            // Seeds
            var sds = (it["seeds"] as? [String: Any]) ?? [:]
            var seedChanged = 0
            for (k, v) in editedSeeds where session.seeds[k] != v {
                sds[k] = max(0, min(maxQuantity, v))
                seedChanged += 1
            }
            if seedChanged > 0 {
                it["seeds"] = sds
                itemDirty = true
                log.append("✓ 种子修改：\(seedChanged) 项")
            }

            // Blueprints
            var bps = (it["blueprints"] as? [String: Any]) ?? [:]
            var bpChanged = 0
            for (k, want) in editedBlueprints where session.blueprints[k] != want {
                if want {
                    bps[k] = session.blueprintsUseInt ? 1 : "Got"
                } else {
                    bps.removeValue(forKey: k)
                }
                bpChanged += 1
            }
            if bpChanged > 0 {
                it["blueprints"] = bps
                itemDirty = true
                log.append("✓ 蓝图修改：\(bpChanged) 项")
            }

            // itemUnlock + plant pots 3~7
            var finalUnlock = editedItemUnlock
            if presets.plantPots != basePresets.plantPots {
                if presets.plantPots {
                    for n in plantPotSlots {
                        let key = "plant_pot\(n)"
                        if !finalUnlock.contains(key) {
                            finalUnlock.append(key)
                        }
                    }
                } else {
                    let potSet = Set(plantPotSlots.map { "plant_pot\($0)" })
                    finalUnlock.removeAll { potSet.contains($0) }
                }
            }
            if finalUnlock != session.itemUnlock {
                it["itemUnlock"] = finalUnlock
                itemDirty = true
                log.append("✓ 花圃盆位与解锁项已更新（共 \(finalUnlock.count) 项）")
            }

            // Plants
            if plantsChanged(orig: session.plants, edited: editedPlants) {
                var arr = (it["plants"] as? [Any]) ?? []
                let maxIdx = editedPlants.map(\.index).max() ?? -1
                while arr.count <= maxIdx {
                    arr.append(NSNull())
                }
                for slot in editedPlants {
                    let trimmed = slot.plantName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if trimmed.isEmpty {
                        arr[slot.index] = NSNull()
                    } else {
                        var obj = (arr[slot.index] as? [String: Any]) ?? [:]
                        obj["plantName"] = trimmed
                        obj["state"] = max(0, min(4, slot.state))
                        obj["watered"] = slot.watered
                        obj["fertilized"] = slot.fertilized
                        arr[slot.index] = obj
                    }
                }
                it["plants"] = arr
                itemDirty = true
                log.append("✓ 花圃植物槽位已更新")
            }

            if itemDirty {
                item = it
                // Sync item mirror into game.data.itemData
                var mirror = (game["itemData"] as? [String: Any]) ?? [:]
                for field in ["materials", "seeds", "blueprints", "itemUnlock", "plants"] {
                    if let val = it[field] {
                        mirror[field] = val
                    }
                }
                game["itemData"] = mirror
                gameDirty = true
            }
        }

        // 6. Statistic (weapons used times)
        if var st = stat {
            var sdata = (st["StatisticsData"] as? [String: Any]) ?? [:]
            var wgs = (sdata["WeaponGameStatisticData"] as? [String: Any]) ?? [:]
            var used = (wgs["_weaponUsedTimes"] as? [String: Any]) ?? [:]
            var wChanged = 0

            if presets.weaponForgePlus8 {
                for (k, v) in used where isWeaponID(k) {
                    let cur = SaveCrypto.intValue(v) ?? 0
                    used[k] = min(maxQuantity, cur + 8)
                    wChanged += 1
                }
                if wChanged > 0 {
                    log.append("✓ 常规武器获取次数 +8（\(wChanged) 把）")
                }
            }
            var manualW = 0
            for (k, v) in editedWeaponUsed where session.weaponUsedTimes[k] != v {
                let target = presets.weaponForgePlus8 ? max(v, (SaveCrypto.intValue(used[k]) ?? 0)) : v
                used[k] = max(0, min(maxQuantity, target))
                manualW += 1
            }
            if manualW > 0 {
                log.append("✓ 武器获取次数细调：\(manualW) 把")
            }
            if wChanged > 0 || manualW > 0 {
                wgs["_weaponUsedTimes"] = used
                sdata["WeaponGameStatisticData"] = wgs
                st["StatisticsData"] = sdata
                stat = st
                statDirty = true
            }
        }

        // 7. Battle Pass (训练补给)
        if presets.unlockBattlePass != basePresets.unlockBattlePass, var bpData = bp {
            if var seasons = bpData["seasonData"] as? [[String: Any]] {
                let want = presets.unlockBattlePass
                var changedCount = 0
                for i in seasons.indices {
                    if var val = seasons[i]["Value"] as? [String: Any] {
                        if (SaveCrypto.boolValue(val["hasBuy"]) ?? false) != want {
                            val["hasBuy"] = want
                            seasons[i]["Value"] = val
                            changedCount += 1
                        }
                    }
                }
                if changedCount > 0 {
                    bpData["seasonData"] = seasons
                    bp = bpData
                    bpDirty = true
                    log.append(want ? "✓ 已开通高级训练补给（战令，变更 \(changedCount) 期）" : "✓ 已关闭高级训练补给（变更 \(changedCount) 期）")
                }
            }
        }

        // 7b. Weapon Skins (weapon_evolution_data)
        let applyAllWeaponSkins = presets.allWeaponSkins && !basePresets.allWeaponSkins
        let targetWeaponSkins = editedWeaponSkins.isEmpty ? session.weaponSkins : editedWeaponSkins
        if applyAllWeaponSkins {
            var we = weaponEvo ?? ["weapons": [String: Any]()]
            var weaponsMap = (we["weapons"] as? [String: Any]) ?? [:]
            var touchedWeapons = 0
            var totalSkinsAdded = 0
            for ws in targetWeaponSkins where !ws.availableSkins.isEmpty {
                var entry = (weaponsMap[ws.weaponKey] as? [String: Any]) ?? [
                    "Name": ws.weaponKey,
                    "Level": ws.level,
                    "CurrentSkinIndex": ws.currentSkinIndex,
                    "UnlockedSkins": [String](),
                ]
                var existingList = (entry["UnlockedSkins"] as? [Any])?.compactMap { $0 as? String } ?? []
                let existingSet = Set(existingList)
                var addedHere = 0
                for sid in ws.availableSkins where !existingSet.contains(sid) {
                    existingList.append(sid)
                    addedHere += 1
                }
                if addedHere > 0 || weaponsMap[ws.weaponKey] == nil {
                    entry["Name"] = ws.weaponKey
                    if entry["Level"] == nil { entry["Level"] = ws.level }
                    if entry["CurrentSkinIndex"] == nil { entry["CurrentSkinIndex"] = 0 }
                    entry["UnlockedSkins"] = existingList
                    weaponsMap[ws.weaponKey] = entry
                    touchedWeapons += 1
                    totalSkinsAdded += addedHere
                }
            }
            if touchedWeapons > 0 {
                we["weapons"] = weaponsMap
                weaponEvo = we
                weaponEvoDirty = true
                log.append("✓ 一键解锁全武器皮肤（涉及 \(touchedWeapons) 把武器，新增 \(totalSkinsAdded) 款皮肤）")
            }
        } else if !editedWeaponSkins.isEmpty {
            let origMap = Dictionary(uniqueKeysWithValues: session.weaponSkins.map { ($0.weaponKey, $0) })
            var we = weaponEvo ?? ["weapons": [String: Any]()]
            var weaponsMap = (we["weapons"] as? [String: Any]) ?? [:]
            var changedWeapons = 0
            for ws in editedWeaponSkins {
                guard let orig = origMap[ws.weaponKey] else { continue }
                if Set(ws.unlockedSkins) == Set(orig.unlockedSkins) && ws.currentSkinIndex == orig.currentSkinIndex {
                    continue
                }
                var entry = (weaponsMap[ws.weaponKey] as? [String: Any]) ?? [
                    "Name": ws.weaponKey,
                    "Level": orig.level,
                    "CurrentSkinIndex": 0,
                    "UnlockedSkins": [String](),
                ]
                entry["Name"] = ws.weaponKey
                if entry["Level"] == nil { entry["Level"] = orig.level }
                entry["UnlockedSkins"] = ws.unlockedSkins
                let unlockedSet = Set(ws.unlockedSkins)
                let wantedIdx = ws.currentSkinIndex
                if wantedIdx > 0 && unlockedSet.contains("\(ws.weaponKey)_s_\(wantedIdx)") {
                    entry["CurrentSkinIndex"] = wantedIdx
                } else {
                    entry["CurrentSkinIndex"] = 0
                }
                weaponsMap[ws.weaponKey] = entry
                changedWeapons += 1
            }
            if changedWeapons > 0 {
                we["weapons"] = weaponsMap
                weaponEvo = we
                weaponEvoDirty = true
                log.append("✓ 武器皮肤单项调整：\(changedWeapons) 把武器")
            }
        }

        // 7c. Season Coin (season_data)
        if let rawNewCoin = editedSeasonCoin, var sd = season {
            let clamped = max(0, min(maxSeasonCoin, rawNewCoin))
            if clamped != session.seasonCoin {
                let delta = clamped - session.seasonCoin
                sd["coin"] = clamped
                if delta > 0 {
                    let oldCum = SaveCrypto.intValue(sd["cumulativeCoinCount"]) ?? 0
                    sd["cumulativeCoinCount"] = max(clamped, oldCum + delta)
                    if var gainedMap = sd["gainedCoinInSeason"] as? [String: Any], !gainedMap.isEmpty {
                        let targetKey: String = {
                            if gainedMap["Escape"] != nil { return "Escape" }
                            return gainedMap.keys.sorted().last ?? "Escape"
                        }()
                        let curVal = SaveCrypto.intValue(gainedMap[targetKey]) ?? 0
                        gainedMap[targetKey] = curVal + delta
                        sd["gainedCoinInSeason"] = gainedMap
                    }
                }
                // 注意：严格保留 gainedCoinToday / gainedCoinThisWeek 原值不变，避免突破每周赛季币获取上限触发异常
                if let wk = SaveCrypto.intValue(sd["gainedCoinThisWeek"]),
                   let td = SaveCrypto.intValue(sd["gainedCoinToday"]),
                   wk < td {
                    sd["gainedCoinThisWeek"] = td
                }
                season = sd
                seasonDirty = true
                log.append("✓ 赛季币已修改：\(session.seasonCoin) → \(clamped)（累计获取已同步，本周获取保持原值不变）")
            }
        }

        // 8. Encode modified files for 1.zip & 2.zip
        var replace1: [String: Data] = [:]
        var replace2: [String: Data] = [:]

        if gameDirty {
            replace1["game.data"] = try SaveCrypto.encryptGameData(game)
        }
        if itemDirty, let it = item {
            try emitShardVariants(dict: it, dtype: "item_data", uid: session.uid, useRijNew: session.useRijNew, existing: session.inner1Names, into: &replace1)
        }
        if statDirty, let st = stat {
            try emitShardVariants(dict: st, dtype: "statistic", uid: session.uid, useRijNew: session.useRijNew, existing: session.inner1Names, into: &replace1)
        }
        if bpDirty, let bpData = bp {
            try emitShardVariants(dict: bpData, dtype: "bp_data", uid: session.uid, useRijNew: session.useRijNew, existing: session.inner1Names, into: &replace1)
        }
        if weaponEvoDirty, let weData = weaponEvo {
            try emitShardVariants(dict: weData, dtype: "weapon_evolution_data", uid: session.uid, useRijNew: session.useRijNew, existing: session.inner1Names, into: &replace1)
        }
        if seasonDirty, let sd = season {
            try emitShardVariants(dict: sd, dtype: "season_data", uid: session.uid, useRijNew: session.useRijNew, existing: session.inner1Names, into: &replace1)
        }
        if plistDirty {
            let plistBytes = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
            replace2[session.plistRelPath] = plistBytes
        }

        let shouldSlim = presets.slimAdCaches && session.cacheFileCount > 0
        guard !replace1.isEmpty || !replace2.isEmpty || shouldSlim else {
            throw GameSaveError.missingFile("没有任何改动可写出（请先勾选修改项）")
        }

        // 9. Rewrite .gamesave (preserving untouched .data.new and all other entries!)
        let outData = try rewriteGamesave(
            originalArchive: session.rawArchiveData,
            replace1: replace1,
            replace2: replace2,
            slimAdCaches: shouldSlim,
            log: &log
        )

        let stamp = Self.timestampString()
        let stem = session.fileName.hasSuffix(".gamesave")
            ? String(session.fileName.dropLast(".gamesave".count))
            : session.fileName
        let suggested = "\(stem).改档\(stamp).gamesave"
        let changedNames = (Array(replace1.keys) + Array(replace2.keys)).sorted()

        return PatchOutput(
            suggestedFileName: suggested,
            data: outData,
            changedFiles: changedNames,
            logLines: log
        )
    }

    // MARK: - Internal helpers

    private static func emitShardVariants(
        dict: [String: Any],
        dtype: String,
        uid: String,
        useRijNew: Bool,
        existing: Set<String>,
        into map: inout [String: Data]
    ) throws {
        let legacyName = "\(dtype)_\(uid)_.data"
        map[legacyName] = try SaveCrypto.encryptShard(dict, filename: legacyName)
        let uidlessLegacy = "\(dtype).data"
        if existing.contains(uidlessLegacy) {
            map[uidlessLegacy] = map[legacyName]
        }
        if useRijNew {
            let newName = "\(dtype)_\(uid)_.data.new"
            let blob = try SaveCrypto.encryptShard(dict, filename: newName)
            map[newName] = blob
            let uidlessNew = "\(dtype).data.new"
            if existing.contains(uidlessNew) {
                map[uidlessNew] = blob
            }
        }
    }

    private static func rewriteGamesave(
        originalArchive: Data,
        replace1: [String: Data],
        replace2: [String: Data],
        slimAdCaches: Bool,
        log: inout [String]
    ) throws -> Data {
        let outer = try ZipReader(data: originalArchive)
        let manifestRaw = try outer.read("manifest.json")
        guard var manifest = try JSONSerialization.jsonObject(with: manifestRaw) as? [String: Any] else {
            throw GameSaveError.missingManifest
        }

        var newInner: [String: Data] = [:]

        if !replace1.isEmpty {
            newInner["1.zip"] = try rewriteInnerZip(try outer.read("1.zip"), replacements: replace1)
            for (rel, bytes) in replace1 {
                log.append("  写入 1.zip:\(rel)（\(bytes.count) B）")
            }
        }
        if !replace2.isEmpty || slimAdCaches {
            let raw2 = try outer.read("2.zip")
            var drop2 = Set<String>()
            if slimAdCaches {
                let r2 = try ZipReader(data: raw2)
                for e in r2.entries where e.name.hasPrefix("Caches/") {
                    drop2.insert(e.name)
                }
            }
            if !replace2.isEmpty || !drop2.isEmpty {
                newInner["2.zip"] = try rewriteInnerZip(raw2, replacements: replace2, drop: drop2)
                for (rel, bytes) in replace2 {
                    log.append("  写入 2.zip:\(rel)（\(bytes.count) B）")
                }
                if !drop2.isEmpty {
                    log.append("✓ 已清理 2.zip 中 Library/Caches 缓存文件：\(drop2.count) 个")
                }
            }
        }
        if slimAdCaches && outer.contains("3.zip") {
            let raw3 = try outer.read("3.zip")
            let r3 = try ZipReader(data: raw3)
            if !r3.entries.isEmpty {
                // 游戏存档工具_2.0 校验每个内层 zip 必须满足 1 <= number_entry <= 100000，
                // 0 个文件会触发「存档文件数量异常」，因此保留最小 1 个极小非广告文件（或占位空文件）。
                var keepNames = Set<String>()
                let smallClean = r3.entries.filter {
                    !$0.name.hasSuffix("/") && !$0.name.hasPrefix("Cache/") && !$0.name.hasSuffix(".mp4") && !$0.name.hasSuffix(".tmp") && $0.uncompressedSize < 4096
                }
                if let first = smallClean.first {
                    keepNames.insert(first.name)
                } else if let smallest = r3.entries.filter({ !$0.name.hasSuffix("/") }).min(by: { $0.uncompressedSize < $1.uncompressedSize }),
                          smallest.uncompressedSize < 4096 {
                    keepNames.insert(smallest.name)
                }

                let w3 = ZipWriter()
                var dropped3 = 0
                for e in r3.entries {
                    if keepNames.contains(e.name) {
                        try w3.add(name: e.name, data: try r3.read(e), compress: e.compressionMethod != 0, template: e)
                    } else {
                        dropped3 += 1
                    }
                }
                if keepNames.isEmpty {
                    try w3.add(name: ".keep", data: Data(), compress: false, template: nil)
                }
                if dropped3 > 0 {
                    newInner["3.zip"] = w3.finalize()
                    log.append("✓ 已清理 3.zip 中 tmp 临时与广告视频文件：\(dropped3) 个")
                }
            }
        }

        // Rebuild manifest.files, rootStatistics, fileCount, totalBytes & innerArchives
        // DIRECTLY from the actual final inner zip central directories so manifest and zip
        // entry counts can NEVER drift out of sync (prevents「存档文件数量不一致」).
        var rebuiltFiles: [[String: Any]] = []
        var totalBytes = 0
        var rootStat: [String: (count: Int, bytes: Int)] = [:]
        let defaultRootMap: [String: String] = ["1.zip": "Documents", "2.zip": "Library", "3.zip": "tmp"]

        if var archives = manifest["innerArchives"] as? [[String: Any]] {
            for i in archives.indices {
                guard let name = archives[i]["name"] as? String else { continue }
                let root = (archives[i]["root"] as? String) ?? defaultRootMap[name] ?? ""
                let blob = try newInner[name] ?? outer.read(name)
                archives[i]["size"] = blob.count
                archives[i]["sha256"] = sha256Hex(blob)
                let zr = try ZipReader(data: blob)
                var cnt = 0
                var bytes = 0
                for e in zr.entries where !e.name.hasSuffix("/") {
                    let sz = Int(e.uncompressedSize)
                    let fullPath = root.isEmpty ? e.name : "\(root)/\(e.name)"
                    rebuiltFiles.append(["path": fullPath, "size": sz])
                    cnt += 1
                    bytes += sz
                }
                rootStat[root] = (cnt, bytes)
                totalBytes += bytes
            }
            manifest["innerArchives"] = archives
        } else {
            // Fallback if innerArchives array is absent
            for (name, root) in [("1.zip", "Documents"), ("2.zip", "Library"), ("3.zip", "tmp")] where outer.contains(name) {
                let blob = try newInner[name] ?? outer.read(name)
                let zr = try ZipReader(data: blob)
                var cnt = 0
                var bytes = 0
                for e in zr.entries where !e.name.hasSuffix("/") {
                    let sz = Int(e.uncompressedSize)
                    rebuiltFiles.append(["path": "\(root)/\(e.name)", "size": sz])
                    cnt += 1
                    bytes += sz
                }
                rootStat[root] = (cnt, bytes)
                totalBytes += bytes
            }
        }

        manifest["files"] = rebuiltFiles
        manifest["totalBytes"] = totalBytes
        manifest["fileCount"] = rebuiltFiles.count

        if var rs = manifest["rootStatistics"] as? [String: [String: Any]] {
            for top in rs.keys {
                let s = rootStat[top] ?? (0, 0)
                rs[top]?["fileCount"] = s.count
                rs[top]?["totalBytes"] = s.bytes
            }
            manifest["rootStatistics"] = rs
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        manifest["createdAt"] = iso.string(from: Date())

        let newManifestData = try JSONSerialization.data(withJSONObject: manifest, options: [.withoutEscapingSlashes])

        let writer = ZipWriter()
        for entry in outer.entries {
            if entry.name == "manifest.json" {
                try writer.add(name: entry.name, data: newManifestData, compress: entry.compressionMethod != 0, template: entry)
            } else if let blob = newInner[entry.name] {
                try writer.add(name: entry.name, data: blob, compress: entry.compressionMethod != 0, template: entry)
            } else {
                try writer.add(name: entry.name, data: try outer.read(entry), compress: entry.compressionMethod != 0, template: entry)
            }
        }
        let finalData = writer.finalize()

        // Read-back verification
        let verifyOuter = try ZipReader(data: finalData)
        var bad = 0
        if !replace1.isEmpty {
            let v1 = try ZipReader(data: try verifyOuter.read("1.zip"))
            for (rel, expected) in replace1 {
                if (try? v1.read(rel)) != expected { bad += 1 }
            }
        }
        if !replace2.isEmpty {
            let v2 = try ZipReader(data: try verifyOuter.read("2.zip"))
            for (rel, expected) in replace2 {
                if (try? v2.read(rel)) != expected { bad += 1 }
            }
        }
        if bad > 0 {
            throw GameSaveError.verificationFailed(bad)
        }
        log.append("✓ 写回校验通过，最终包大小：\(ByteCountFormatter.string(fromByteCount: Int64(finalData.count), countStyle: .file))")
        return finalData
    }

    private static func rewriteInnerZip(_ blob: Data, replacements: [String: Data], drop: Set<String> = []) throws -> Data {
        let reader = try ZipReader(data: blob)
        let writer = ZipWriter()
        var written = Set<String>()
        for entry in reader.entries {
            if drop.contains(entry.name) {
                continue
            }
            if let repl = replacements[entry.name] {
                try writer.add(name: entry.name, data: repl, compress: entry.compressionMethod != 0, template: entry)
                written.insert(entry.name)
            } else {
                try writer.add(name: entry.name, data: try reader.read(entry), compress: entry.compressionMethod != 0, template: entry)
            }
        }
        for (rel, data) in replacements.sorted(by: { $0.key < $1.key }) where !written.contains(rel) && !drop.contains(rel) {
            try writer.add(name: rel, data: data, compress: true, template: nil)
        }
        return writer.finalize()
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func timestampString() -> String {
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        return df.string(from: Date())
    }

    private static func hasAccountData(prefix: String, plist: [String: Any], inner1Names: Set<String>) -> Bool {
        guard !prefix.isEmpty, prefix.uppercased() != "LOCAL" else { return false }
        return inner1Names.contains("item_data_\(prefix)_.data.new")
            || inner1Names.contains("item_data_\(prefix)_.data")
            || inner1Names.contains("setting_\(prefix)_.data.new")
            || inner1Names.contains("setting_\(prefix)_.data")
            || plist["\(prefix)_c0_unlock"] != nil
            || plist["\(prefix)_has_tutorial"] != nil
    }

    private static func detectAccountIDs(plist: [String: Any], inner1Names: Set<String>) throws -> (prefixUID: String, chillyUid: String) {
        // 1. 先解析凉屋数字 UID (chillyUid)
        var numericUID: String? = nil
        for key in ["last_account_id", "last_chilly_uid"] {
            if let s = plist[key] as? String, !s.isEmpty, s.allSatisfy(\.isNumber) {
                numericUID = s
                break
            }
            if let i = SaveCrypto.intValue(plist[key]), i > 0 {
                numericUID = String(i)
                break
            }
        }
        var appleSub: String? = nil
        if let sdkStr = plist["SdkUserCacheV2#1"] as? String,
           let sdkData = sdkStr.data(using: .utf8),
           let sdkObj = try? JSONSerialization.jsonObject(with: sdkData) as? [String: Any] {
            if numericUID == nil, let idVal = SaveCrypto.intValue(sdkObj["Id"]), idVal > 0 {
                numericUID = String(idVal)
            }
            if let native = sdkObj["NativeUserInfo"] as? [String: Any],
               let nType = native["type"] as? String, nType.lowercased() == "apple",
               let nid = native["id"] as? String, !nid.isEmpty {
                appleSub = nid
            } else if let apple = sdkObj["Apple"] as? [String: Any],
                      let sub = apple["sub"] as? String, !sub.isEmpty {
                appleSub = sub
            }
        }
        if numericUID == nil {
            for ckey in ["cloudSaveId", "cloud_save_id"] {
                if let cid = plist[ckey] as? String {
                    for pre in ["IOS_", "TapTap_"] {
                        if let range = cid.range(of: pre) {
                            let digits = cid[range.upperBound...].prefix(while: \.isNumber)
                            if !digits.isEmpty {
                                numericUID = String(digits)
                                break
                            }
                        }
                    }
                }
                if numericUID != nil { break }
            }
        }

        // 2. 解析实际用于分片文件名与 plist 键名的前缀 (Apple 登录用 sub，普通登录用数字 UID)
        if let sub = appleSub, hasAccountData(prefix: sub, plist: plist, inner1Names: inner1Names) {
            return (sub, numericUID ?? sub)
        }
        if let num = numericUID,
           let mapStr = plist["AccountSaveSettingsIds"] as? String,
           let mapData = mapStr.data(using: .utf8),
           let mapObj = try? JSONSerialization.jsonObject(with: mapData) as? [String: Any] {
            // 优先匹配非纯数字（如 Apple sub）映射到当前 chillyUid 的键，其次匹配同名键
            let matchingKeys = mapObj.compactMap { (k, v) -> String? in
                let vs = (v as? String) ?? SaveCrypto.intValue(v).map(String.init)
                return vs == num ? k : nil
            }
            if let appleKey = matchingKeys.first(where: { $0.contains(".") && hasAccountData(prefix: $0, plist: plist, inner1Names: inner1Names) }) {
                return (appleKey, num)
            }
            if let anyKey = matchingKeys.first(where: { hasAccountData(prefix: $0, plist: plist, inner1Names: inner1Names) }) {
                return (anyKey, num)
            }
        }
        if let histStr = plist["UsedAccountsHistory"] as? String,
           let histData = histStr.data(using: .utf8),
           let histObj = try? JSONSerialization.jsonObject(with: histData) as? [String: Any],
           let list = histObj["_list"] as? [String] {
            for candidate in list where hasAccountData(prefix: candidate, plist: plist, inner1Names: inner1Names) {
                if let num = numericUID, candidate == num || candidate.contains(".") {
                    return (candidate, num)
                }
                if numericUID == nil {
                    return (candidate, candidate)
                }
            }
        }
        if let num = numericUID, hasAccountData(prefix: num, plist: plist, inner1Names: inner1Names) {
            return (num, num)
        }

        // 3. Fallback: 扫描 item_data_<prefix>_.data(.new)（兼容数字 UID 与 Apple 前缀，排除 LOCAL）
        var found: [String] = []
        for name in inner1Names.sorted() {
            if name.hasPrefix("item_data_"),
               let under = name.range(of: "_.data") {
                let mid = String(name[name.index(name.startIndex, offsetBy: "item_data_".count)..<under.lowerBound])
                if !mid.isEmpty && mid.uppercased() != "LOCAL" && !found.contains(mid) {
                    found.append(mid)
                }
            }
        }
        if let first = found.first {
            return (first, numericUID ?? first)
        }
        if let num = numericUID {
            return (num, num)
        }
        throw GameSaveError.uidNotFound
    }

    private static func loadShard(
        inner: ZipReader,
        dtype: String,
        uid: String,
        preferNew: Bool
    ) throws -> (String?, [String: Any]?) {
        let candidates = preferNew
            ? ["\(dtype)_\(uid)_.data.new", "\(dtype)_\(uid)_.data", "\(dtype).data.new", "\(dtype).data"]
            : ["\(dtype)_\(uid)_.data", "\(dtype)_\(uid)_.data.new", "\(dtype).data", "\(dtype).data.new"]
        for name in candidates where inner.contains(name) {
            let blob = try inner.read(name)
            let dict = try SaveCrypto.decryptShard(blob, filename: name)
            return (name, dict)
        }
        return (nil, nil)
    }

    private static func buildHeroIndexMap(gameDict: [String: Any]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (i, h) in ChineseCatalog.heroIndexOrder.enumerated() {
            map[h] = i
        }
        if let hu = gameDict["heroUnlock"] as? [String: Any] {
            var next = map.count
            for k in hu.keys.sorted() where map[k] == nil {
                map[k] = next
                next += 1
            }
        }
        return map
    }

    private static func buildPetIndexMap(gameDict: [String: Any]) -> [String: Int] {
        var map: [String: Int] = [:]
        for (i, p) in canonicalPetOrder.enumerated() {
            map[p] = i
        }
        if let pu = gameDict["petUnlock"] as? [String: Any] {
            var next = map.count
            for k in pu.keys.sorted() where map[k] == nil {
                map[k] = next
                next += 1
            }
        }
        return map
    }

    private static func buildHeroes(gameDict: [String: Any]) -> [HeroModel] {
        let hu = (gameDict["heroUnlock"] as? [String: Any]) ?? [:]
        let hl = (gameDict["heroLevel"] as? [String: Any]) ?? [:]
        let hsu = (gameDict["heroSkillUnlock"] as? [String: Any]) ?? [:]
        let sl = (gameDict["skinLock"] as? [String: Any]) ?? [:]

        var ordered: [String] = ChineseCatalog.heroIndexOrder.filter { hu[$0] != nil || sl[$0] != nil }
        let extra = Set(hu.keys).union(sl.keys).subtracting(ordered).sorted()
        ordered.append(contentsOf: extra)

        return ordered.map { hero in
            let unlocked = SaveCrypto.boolValue(hu[hero]) ?? false
            let level = SaveCrypto.intValue(hl[hero]) ?? 0
            let rawSkills = (hsu[hero] as? [[String: Any]]) ?? []
            let skills = rawSkills.compactMap { e -> SkillEntry? in
                guard let k = SaveCrypto.intValue(e["Key"]) else { return nil }
                return SkillEntry(key: k, unlocked: SaveCrypto.boolValue(e["Value"]) ?? false)
            }.sorted { $0.key < $1.key }

            let rawSkins = (sl[hero] as? [[String: Any]]) ?? []
            let skins = rawSkins.compactMap { e -> SkinEntry? in
                guard let k = SaveCrypto.intValue(e["Key"]) else { return nil }
                let owned = (SaveCrypto.intValue(e["Value"]) ?? 0) == 1
                return SkinEntry(key: k, owned: owned)
            }.sorted { $0.key < $1.key }

            return HeroModel(name: hero, unlocked: unlocked, level: level, skills: skills, skins: skins)
        }
    }

    private static func buildPets(gameDict: [String: Any]) -> [String: Bool] {
        let pu = (gameDict["petUnlock"] as? [String: Any]) ?? [:]
        var out: [String: Bool] = [:]
        for (k, v) in pu {
            out[k] = SaveCrypto.boolValue(v) ?? false
        }
        return out
    }

    private static func extractIntDict(_ raw: Any?) -> [String: Int] {
        guard let d = raw as? [String: Any] else { return [:] }
        var out: [String: Int] = [:]
        for (k, v) in d {
            out[k] = SaveCrypto.intValue(v) ?? 0
        }
        return out
    }

    private static func extractBlueprints(_ raw: Any?, isNew: Bool) -> ([String: Bool], Bool) {
        guard let d = raw as? [String: Any] else { return ([:], isNew) }
        var out: [String: Bool] = [:]
        var sawInt = false
        for (k, v) in d {
            if let s = v as? String {
                out[k] = (s == "Got" || s == "Researched")
            } else if let i = SaveCrypto.intValue(v) {
                sawInt = true
                out[k] = (i == 1 || i == 2)
            }
        }
        return (out, sawInt || isNew)
    }

    private static func extractPlants(_ raw: Any?) -> [PlantSlot] {
        let arr = (raw as? [Any]) ?? []
        let count = max(arr.count, 8)
        return (0..<count).map { i in
            if i < arr.count, let obj = arr[i] as? [String: Any] {
                return PlantSlot(
                    index: i,
                    plantName: (obj["plantName"] as? String) ?? "",
                    state: SaveCrypto.intValue(obj["state"]) ?? 0,
                    watered: SaveCrypto.boolValue(obj["watered"]) ?? false,
                    fertilized: SaveCrypto.boolValue(obj["fertilized"]) ?? false
                )
            }
            return PlantSlot(index: i, plantName: "", state: 0, watered: false, fertilized: false)
        }
    }

    private static func extractRoomLevels(gameDict: [String: Any]) -> [String: Int] {
        let rl = (gameDict["roomObjectLevel"] as? [String: Any]) ?? [:]
        var out: [String: Int] = [:]
        for k in defaultRoomKeys { out[k] = 0 }
        for (k, v) in rl {
            out[k] = SaveCrypto.intValue(v) ?? 0
        }
        return out
    }

    private static func extractWeaponUsedTimes(statDict: [String: Any]?) -> [String: Int] {
        guard let sd = statDict?["StatisticsData"] as? [String: Any],
              let wgs = sd["WeaponGameStatisticData"] as? [String: Any],
              let used = wgs["_weaponUsedTimes"] as? [String: Any] else {
            return [:]
        }
        var out: [String: Int] = [:]
        for (k, v) in used where isWeaponID(k) {
            out[k] = SaveCrypto.intValue(v) ?? 0
        }
        return out
    }

    private static func buildWeaponSkins(
        weaponEvoDict: [String: Any]?,
        catalog: [String: [String]]
    ) -> [WeaponSkinState] {
        let weaponsMap = (weaponEvoDict?["weapons"] as? [String: Any]) ?? [:]
        var allKeys = Set(catalog.keys)
        for (k, v) in weaponsMap {
            if let dict = v as? [String: Any],
               let unlocked = dict["UnlockedSkins"] as? [Any], !unlocked.isEmpty {
                allKeys.insert(k)
            }
        }
        let sortedKeys = allKeys.sorted()
        return sortedKeys.compactMap { wid -> WeaponSkinState? in
            let entry = weaponsMap[wid] as? [String: Any]
            let level = SaveCrypto.intValue(entry?["Level"]) ?? 0
            let curIdx = SaveCrypto.intValue(entry?["CurrentSkinIndex"]) ?? 0
            let unlocked = (entry?["UnlockedSkins"] as? [Any])?.compactMap { $0 as? String } ?? []
            var availSet = Set(catalog[wid] ?? [])
            for u in unlocked { availSet.insert(u) }
            guard !availSet.isEmpty else { return nil }
            let avail = availSet.sorted { a, b in
                let ia = Int(a.split(separator: "_").last ?? "") ?? 9999
                let ib = Int(b.split(separator: "_").last ?? "") ?? 9999
                return ia != ib ? ia < ib : a < b
            }
            return WeaponSkinState(
                weaponKey: wid,
                level: level,
                currentSkinIndex: curIdx,
                unlockedSkins: unlocked,
                availableSkins: avail
            )
        }
    }

    private static func extractBattlePass(bpDict: [String: Any]?) -> BattlePassInfo {
        guard let seasons = bpDict?["seasonData"] as? [[String: Any]], !seasons.isEmpty else {
            return BattlePassInfo(loaded: false, latestSeason: nil, latestLevel: 0, latestHasBuy: false)
        }
        var parsed: [(sid: Int, level: Int, hasBuy: Bool)] = []
        for e in seasons {
            if let v = e["Value"] as? [String: Any] {
                let sid = SaveCrypto.intValue(v["seasonID"]) ?? SaveCrypto.intValue(e["Key"]) ?? 0
                let lvl = SaveCrypto.intValue(v["curLevel"]) ?? 0
                let buy = SaveCrypto.boolValue(v["hasBuy"]) ?? false
                parsed.append((sid, lvl, buy))
            }
        }
        parsed.sort { $0.sid < $1.sid }
        if let latest = parsed.last {
            return BattlePassInfo(loaded: true, latestSeason: latest.sid, latestLevel: latest.level, latestHasBuy: latest.hasBuy)
        }
        return BattlePassInfo(loaded: false, latestSeason: nil, latestLevel: 0, latestHasBuy: false)
    }

    private static func plantsChanged(orig: [PlantSlot], edited: [PlantSlot]) -> Bool {
        if orig.count != edited.count { return true }
        for (a, b) in zip(orig, edited) {
            if a.plantName != b.plantName || a.state != b.state || a.watered != b.watered || a.fertilized != b.fertilized {
                return true
            }
        }
        return false
    }
}
