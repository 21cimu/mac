import Foundation

/// 加载打包进 App 的官方中文词库（strings.json），与桌面版 gui/i18n/loader.py 逻辑保持一致。
public final class ChineseCatalog {
    public static let shared = ChineseCatalog()

    public let heroes: [String: String]
    public let pets: [String: String]
    public let weapons: [String: String]
    public let entities: [String: String]
    public let bosses: [String: String]
    public let skins: [String: [String: String]]
    public let skills: [String: [String: String]]
    public let skillRatings: [String: [String: String]]
    public let weaponSkins: [String: [String]]
    public let weaponSkinNames: [String: String]

    private let heroByLower: [String: (key: String, zh: String)]

    public static let heroIndexOrder: [String] = [
        "Knight", "Ranger", "Mage", "Assassin", "Alchemist", "Engineer",
        "Vampire", "Paladin", "Elves", "Werewolf", "Priest", "Druid",
        "Robot", "Viking", "Necromancer", "Officer", "Taoist", "Transcendent",
        "Envoy", "Beheaded", "Ninja", "SpecialForces", "Airbender", "Warlock",
        "Miner", "TrapMaster", "CostumePrince", "Doctor", "SwordMaster", "Lancer",
        "Warliege", "ArcaneKnight", "Astrologist", "Fighter", "Joker", "Bard",
        "Shooter", "AiGirl", "Captain", "YinYang", "GunsExpert", "LadyChef",
    ]

    public static let gardenMaterialKeys: [String] = [
        "material_wood", "material_iron", "material_fertilize", "material_grain", "material_cell",
    ]

    private static let magicColors: [String: String] = [
        "red": "红色", "blue": "蓝色", "green": "绿色", "orange": "橙色",
        "purple": "紫色", "cyan": "青色", "black": "黑色",
    ]

    private static let roomFacilities: [String: String] = [
        "Chest": "储物箱", "Safe": "保险箱", "Book": "书架", "Planet": "星球仪",
        "CatFood": "猫粮机", "Motorcycle": "摩托车", "ItemEggMachine": "扭蛋机",
        "ItemTrashCan": "垃圾桶", "ItemDrinkSeller": "饮料机",
    ]

    public init(url: URL? = nil) {
        let targetURL = url ?? Bundle.main.url(forResource: "strings", withExtension: "json")
        var raw: [String: Any] = [:]
        if let u = targetURL, let data = try? Data(contentsOf: u),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            raw = obj
        }
        self.heroes = raw["heroes"] as? [String: String] ?? [:]
        self.pets = raw["pets"] as? [String: String] ?? [:]
        self.weapons = raw["weapons"] as? [String: String] ?? [:]
        self.entities = raw["entities"] as? [String: String] ?? [:]
        self.bosses = raw["bosses"] as? [String: String] ?? [:]
        self.skins = raw["skins"] as? [String: [String: String]] ?? [:]
        self.skills = raw["skills"] as? [String: [String: String]] ?? [:]
        self.skillRatings = raw["skill_ratings"] as? [String: [String: String]] ?? [:]
        self.weaponSkins = raw["weapon_skins"] as? [String: [String]] ?? [:]
        self.weaponSkinNames = raw["weapon_skin_names"] as? [String: String] ?? [:]

        var lower: [String: (String, String)] = [:]
        for (k, v) in self.heroes {
            lower[k.lowercased()] = (k, v)
        }
        self.heroByLower = lower
    }

    public func heroName(_ key: String) -> String {
        heroes[key] ?? heroByLower[key.lowercased()]?.zh ?? key
    }

    public func petName(_ key: String) -> String {
        pets[key] ?? key
    }

    public func skinName(hero: String, index: Int) -> String {
        let map = skins[hero] ?? heroByLower[hero.lowercased()].flatMap { skins[$0.key] }
        if let name = map?[String(index)], !name.isEmpty {
            return name
        }
        return index == 0 ? "默认" : "皮肤 \(index)"
    }

    public func skillName(hero: String, index: Int) -> String {
        let map = skills[hero] ?? heroByLower[hero.lowercased()].flatMap { skills[$0.key] }
        if let name = map?[String(index)], !name.isEmpty {
            return name
        }
        return "技能 \(index + 1)"
    }

    public func skillRating(hero: String, index: Int) -> String? {
        let map = skillRatings[hero] ?? heroByLower[hero.lowercased()].flatMap { skillRatings[$0.key] }
        if let rating = map?[String(index)], !rating.isEmpty {
            return rating
        }
        return nil
    }

    public func weaponSkinIndex(from skinID: String) -> Int? {
        if let m = matchRegex(#"_s_(\d+)$"#, skinID), let idx = Int(m[1]) {
            return idx
        }
        return nil
    }

    public func weaponSkinLabel(_ skinID: String) -> String {
        let base: String
        if let idx = weaponSkinIndex(from: skinID) {
            base = "皮肤 \(idx)"
        } else {
            base = skinID
        }
        if let nm = weaponSkinNames[skinID], !nm.isEmpty {
            return "\(base) · \(nm)"
        }
        return base
    }

    public func plantCatalog() -> [(key: String, name: String)] {
        entities
            .filter { $0.key.hasPrefix("plant_") && !$0.key.hasSuffix("_seed") && !$0.key.hasPrefix("plant_pot") }
            .map { (key: $0.key, name: $0.value) }
            .sorted { $0.name < $1.name }
    }

    public func lookupWeapon(_ wid: String) -> String? {
        if let w = weapons[wid] { return w }
        if wid.hasPrefix("weapon_"), let num = Int(wid.dropFirst("weapon_".count)) {
            let padded = String(format: "weapon_%03d", num)
            if let w = weapons[padded] { return w }
            if let w = weapons["weapon_\(num)"] { return w }
        }
        return nil
    }

    public func entityName(_ key: String) -> String {
        if key.isEmpty { return key }
        if let v = entities[key] { return v }
        if let v = weapons[key] { return v }
        if let v = heroes[key] { return v }
        if let v = pets[key] { return v }
        if let v = bosses[key] { return v }

        let stripped = key.hasSuffix(".") ? String(key.dropLast()) : key
        if stripped != key {
            if let v = entities[stripped] { return v }
            if let v = weapons[stripped] { return v }
        }
        return inferName(stripped) ?? key
    }

    private func inferName(_ key: String) -> String? {
        if let v = Self.roomFacilities[key] { return v }

        if key.hasPrefix("material_magic_") {
            let c = String(key.dropFirst("material_magic_".count))
            return "\(Self.magicColors[c] ?? c)魔法碎片"
        }
        if key.hasPrefix("material_weapon_fragment_") {
            let wid = String(key.dropFirst("material_weapon_fragment_".count))
            if let w = lookupWeapon(wid) { return "武器碎片 · \(w)" }
            return "武器碎片 #\(wid.replacingOccurrences(of: "weapon_", with: ""))"
        }
        if key.hasPrefix("material_generic_weapon_fragment_") {
            let n = String(key.dropFirst("material_generic_weapon_fragment_".count))
            return "通用武器进化碎片 \(n)"
        }
        if key.hasPrefix("material_skin_fragment_") {
            let sub = String(key.dropFirst("material_skin_fragment_".count))
            if let b = bosses[sub] { return "皮肤碎片 · \(b)" }
            if let m = matchRegex(#"^c(\d+)_s0*(\d+)$"#, sub),
               let ci = Int(m[1]), let si = Int(m[2]),
               ci >= 0 && ci < Self.heroIndexOrder.count {
                let hk = Self.heroIndexOrder[ci]
                return "皮肤碎片 · \(heroName(hk))·\(skinName(hero: hk, index: si))"
            }
            return "皮肤碎片 · \(sub)"
        }
        if let m = matchRegex(#"^material_skill_(\w+)_(\d+)$"#, key) {
            return "\(heroName(m[1])) 技能书 \(m[2])"
        }
        if key.hasPrefix("material_tape_") {
            let s = String(key.dropFirst("material_tape_".count)).replacingOccurrences(of: "_", with: " ")
            return "磁带 · \(s)"
        }
        if let m = matchRegex(#"^material_c(\d+)_book_(\d+)$"#, key), let ci = Int(m[1]) {
            if ci >= 0 && ci < Self.heroIndexOrder.count {
                return "\(heroName(Self.heroIndexOrder[ci])) 专属书籍 \(m[2])"
            }
            return "角色书籍 C\(m[1])-\(m[2])"
        }
        if key.hasPrefix("plant_") && key.hasSuffix("_seed") {
            let baseKey = String(key.dropLast("_seed".count))
            if let base = entities[baseKey] { return "\(base)种子" }
        }
        if let m = matchRegex(#"^plant_pot(\d+)$"#, key) {
            return "花圃盆位 \(m[1])"
        }
        if let m = matchRegex(#"^garden_skin_(\d+)$"#, key) { return "花园皮肤 \(m[1])" }
        if let m = matchRegex(#"^work_shop_skin_(\d+)$"#, key) { return "工坊皮肤 \(m[1])" }
        if let m = matchRegex(#"^magic_area_skin_(\d+)$"#, key) { return "魔法区皮肤 \(m[1])" }
        if let m = matchRegex(#"^multi_room_skin_(\d+)$"#, key) { return "客厅皮肤 \(m[1])" }
        if let m = matchRegex(#"^hall_skin_(\d+)$"#, key) { return "大厅皮肤 \(m[1])" }

        if key.hasPrefix("blueprint_evolution_") {
            let wid = String(key.dropFirst("blueprint_evolution_".count))
            if let w = lookupWeapon(wid) { return "武器进化蓝图 · \(w)" }
            return "武器进化蓝图 #\(wid.replacingOccurrences(of: "weapon_", with: ""))"
        }
        if key.hasPrefix("blueprint_weapon_") {
            let wid = String(key.dropFirst("blueprint_".count))
            if let w = lookupWeapon(wid) { return "武器蓝图 · \(w)" }
            return "武器蓝图 #\(wid.replacingOccurrences(of: "weapon_", with: ""))"
        }
        if let m = matchRegex(#"^blueprint_skin_(\w+)_(\d+)$"#, key), let si = Int(m[2]) {
            if let h = heroByLower[m[1].lowercased()] {
                return "皮肤蓝图 · \(h.zh)·\(skinName(hero: h.key, index: si))"
            }
            return "\(m[1]) 皮肤蓝图 \(si)"
        }
        if let m = matchRegex(#"^blueprint_skill_(\w+)_(\d+)$"#, key) {
            return "技能蓝图 · \(heroName(m[1])) 技能 \(m[2])"
        }
        if let m = matchRegex(#"^blueprint_(transform_weapon_(\w+))$"#, key) {
            let h = heroName(m[2])
            if let tw = lookupWeapon(m[1]) {
                return "变身武器蓝图 · \(tw)（\(h)）"
            }
            return "\(h) 变身武器蓝图"
        }
        if let m = matchRegex(#"^blueprint_(m_mech_\w+|m_mecha_\w+)$"#, key) {
            if let mn = lookupWeapon(m[1]) { return "机甲蓝图 · \(mn)" }
            return "机甲蓝图 · \(m[1])"
        }
        if key.hasPrefix("blueprint_room_decorate_") {
            let deco = String(key.dropFirst("blueprint_room_decorate_".count)).replacingOccurrences(of: "_", with: " ")
            return "房间装饰蓝图 · \(deco)"
        }
        return nil
    }

    private func matchRegex(_ pattern: String, _ text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let m = re.firstMatch(in: text, range: range) else { return nil }
        return (0..<m.numberOfRanges).map { idx in
            let r = m.range(at: idx)
            guard r.location != NSNotFound, let sr = Range(r, in: text) else { return "" }
            return String(text[sr])
        }
    }
}
