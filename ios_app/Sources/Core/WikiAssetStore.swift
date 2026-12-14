import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// 离线 Wiki 图鉴资源定位与内存缓存管理器。
/// 所有图片由 scripts/sync_wiki_assets.py 抓取并压缩为 WebP，打包到 App Bundle 的 WikiAssets/ 目录中。
/// 当 WikiAssets/ 为空或某项资源尚未收录时，所有查询均安全返回 nil，由 UI 优雅回退至 SF Symbols。
public final class WikiAssetStore {
    public static let shared = WikiAssetStore()

    public struct MetaInfo: Decodable {
        public let updatedAt: String?
        public let counts: [String: Int]?
        public let totalFiles: Int?
        public let totalBytes: Int64?

        enum CodingKeys: String, CodingKey {
            case updatedAt = "updated_at"
            case counts
            case totalFiles = "total_files"
            case totalBytes = "total_bytes"
        }
    }

    public struct ItemAssetMatch {
        public let url: URL
        public let isPixelArt: Bool
        public let badgeIcon: String?
    }

    public let rootURL: URL?
    public let meta: MetaInfo?

    private let fm = FileManager.default
    private let heroCanonicalByLower: [String: String]

    #if canImport(UIKit)
    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 320
        c.totalCostLimit = 48 * 1024 * 1024
        return c
    }()
    #endif

    public init(bundle: Bundle = .main, rootURL: URL? = nil) {
        if let custom = rootURL {
            self.rootURL = custom
        } else if let res = bundle.resourceURL {
            let candidate = res.appendingPathComponent("WikiAssets", isDirectory: true)
            self.rootURL = FileManager.default.fileExists(atPath: candidate.path) ? candidate : nil
        } else {
            self.rootURL = nil
        }

        var lowerMap: [String: String] = [:]
        for hk in ChineseCatalog.heroIndexOrder {
            lowerMap[hk.lowercased()] = hk
        }
        self.heroCanonicalByLower = lowerMap

        if let root = self.rootURL {
            let metaURL = root.appendingPathComponent("meta.json")
            if let data = try? Data(contentsOf: metaURL),
               let decoded = try? JSONDecoder().decode(MetaInfo.self, from: data) {
                self.meta = decoded
            } else {
                self.meta = nil
            }
        } else {
            self.meta = nil
        }
    }

    public var hasAssets: Bool {
        if let total = meta?.totalFiles, total > 0 { return true }
        guard let root = rootURL else { return false }
        let heroesDir = root.appendingPathComponent("heroes", isDirectory: true)
        if let list = try? fm.contentsOfDirectory(atPath: heroesDir.path) {
            return list.contains { $0.hasSuffix(".webp") }
        }
        return false
    }

    // MARK: - 路径定位（O(1) 文件存在性探测）

    private func existingURL(_ folder: String, _ name: String) -> URL? {
        guard let root = rootURL, !name.isEmpty else { return nil }
        let url = root
            .appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent("\(name).webp")
        return fm.fileExists(atPath: url.path) ? url : nil
    }

    private func canonicalHeroKey(_ raw: String) -> String {
        heroCanonicalByLower[raw.lowercased()] ?? raw
    }

    public func heroSpriteURL(hero: String, skinIndex: Int = 0) -> URL? {
        let hk = canonicalHeroKey(hero)
        return existingURL("heroes", "\(hk)_\(skinIndex)_sprite")
    }

    public func heroArtURL(hero: String, skinIndex: Int = 0) -> URL? {
        let hk = canonicalHeroKey(hero)
        return existingURL("heroes", "\(hk)_\(skinIndex)_art")
    }

    public func skillIconURL(hero: String, skillIndex: Int) -> URL? {
        let hk = canonicalHeroKey(hero)
        return existingURL("skills", "\(hk)_\(skillIndex)")
    }

    public func petSpriteURL(petKey: String) -> URL? {
        existingURL("pets", petKey)
    }

    public func weaponSpriteURL(weaponKey: String) -> URL? {
        if let u = existingURL("weapons", weaponKey) { return u }
        if weaponKey.hasPrefix("weapon_"), let num = Int(weaponKey.dropFirst("weapon_".count)) {
            let padded = String(format: "weapon_%03d", num)
            if let u = existingURL("weapons", padded) { return u }
            if let u = existingURL("weapons", "weapon_\(num)") { return u }
        }
        return nil
    }

    public func weaponSkinSpriteURL(skinID: String, weaponKey: String? = nil) -> URL? {
        if let u = existingURL("weapon_skins", skinID) { return u }
        if let wk = weaponKey {
            return weaponSpriteURL(weaponKey: wk)
        }
        return nil
    }

    /// 物品（材料 / 种子 / 植物 / 蓝图 / 客厅设施）智能路由：
    /// 优先查 items/<key>.webp，其次自动复用已打包的角色皮肤图、技能图、武器图与植物图，避免重复占包体。
    public func itemAsset(for entityKey: String) -> ItemAssetMatch? {
        guard !entityKey.isEmpty else { return nil }

        // 1. 直接命中 items/
        if let u = existingURL("items", entityKey) {
            return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: nil)
        }

        // 2. 种子：优先复用对应植物图 + 种子角标，否则回退通用种子图标
        if entityKey.hasPrefix("plant_") && entityKey.hasSuffix("_seed") {
            let base = String(entityKey.dropLast("_seed".count))
            if let u = existingURL("items", base) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "leaf.fill")
            }
            if let u = existingURL("items", "_seed_default") {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: nil)
            }
        }

        // 3. 皮肤碎片：material_skin_fragment_c<ci>_s<si> -> 复用对应英雄皮肤像素图
        if entityKey.hasPrefix("material_skin_fragment_") {
            let sub = String(entityKey.dropFirst("material_skin_fragment_".count))
            if let m = matchRegex(#"^c(\d+)_s0*(\d+)$"#, sub),
               let ci = Int(m[1]), let si = Int(m[2]),
               ci >= 0 && ci < ChineseCatalog.heroIndexOrder.count {
                let hk = ChineseCatalog.heroIndexOrder[ci]
                if let u = heroSpriteURL(hero: hk, skinIndex: si) {
                    return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "sparkles")
                }
            }
        }

        // 4. 武器碎片 & 武器蓝图 & 武器进化蓝图 -> 复用武器图
        if entityKey.hasPrefix("material_weapon_fragment_") {
            let wid = String(entityKey.dropFirst("material_weapon_fragment_".count))
            if let u = weaponSpriteURL(weaponKey: wid) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "puzzlepiece.fill")
            }
        }
        if entityKey.hasPrefix("blueprint_evolution_") {
            let wid = String(entityKey.dropFirst("blueprint_evolution_".count))
            if let u = weaponSpriteURL(weaponKey: wid) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "doc.fill")
            }
        }
        if entityKey.hasPrefix("blueprint_weapon_") {
            let wid = String(entityKey.dropFirst("blueprint_".count))
            if let u = weaponSpriteURL(weaponKey: wid) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "doc.fill")
            }
        }
        if let m = matchRegex(#"^blueprint_(transform_weapon_\w+|m_mech_\w+|m_mecha_\w+)$"#, entityKey) {
            if let u = weaponSpriteURL(weaponKey: m[1]) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "doc.fill")
            }
        }

        // 5. 皮肤蓝图：blueprint_skin_<hero>_<si>
        if let m = matchRegex(#"^blueprint_skin_(\w+)_(\d+)$"#, entityKey), let si = Int(m[2]) {
            if let u = heroSpriteURL(hero: m[1], skinIndex: si) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: "doc.fill")
            }
        }

        // 6. 技能书 & 技能蓝图
        if let m = matchRegex(#"^(?:material|blueprint)_skill_(\w+)_(\d+)$"#, entityKey), let idx = Int(m[2]) {
            let isBP = entityKey.hasPrefix("blueprint_")
            if let u = skillIconURL(hero: m[1], skillIndex: max(0, idx - 1)) ?? skillIconURL(hero: m[1], skillIndex: idx) {
                return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: isBP ? "doc.fill" : "bolt.fill")
            }
        }

        // 7. 磁带 / 通用蓝图回退图标
        if entityKey.hasPrefix("material_tape_"), let u = existingURL("items", "_tape_default") {
            return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: nil)
        }
        if entityKey.hasPrefix("blueprint_"), let u = existingURL("items", "_blueprint_default") {
            return ItemAssetMatch(url: u, isPixelArt: true, badgeIcon: nil)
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

    // MARK: - UIImage 解码与内存缓存（仅 iOS / UIKit）

    #if canImport(UIKit)
    public func cachedImage(for url: URL) -> UIImage? {
        cache.object(forKey: url.path as NSString)
    }

    public func loadImage(for url: URL) async -> UIImage? {
        let key = url.path as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        let decoded: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url),
                  let raw = UIImage(data: data) else { return nil }
            return raw.preparingForDisplay() ?? raw
        }.value

        if let img = decoded {
            let cost = Int(img.size.width * img.size.height * img.scale * img.scale * 4)
            cache.setObject(img, forKey: key, cost: max(1, cost))
        }
        return decoded
    }
    #endif
}
