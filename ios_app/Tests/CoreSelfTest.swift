import Foundation
import CryptoKit

func expect(_ cond: Bool, _ msg: String) {
    if !cond {
        fputs("FAIL: \(msg)\n", stderr)
        exit(1)
    }
}

@main
struct CoreSelfTest {
    static func main() throws {
        // 1. Test XOR, DES, AES-256-CBC round-trips
        let sampleGame: [String: Any] = ["gems": 1234, "heroUnlock": ["Knight": true]]
        let gameEnc = try SaveCrypto.encryptGameData(sampleGame)
        let gameDec = try SaveCrypto.decryptGameData(gameEnc)
        expect(SaveCrypto.intValue(gameDec["gems"]) == 1234, "game.data XOR round-trip")

        let sampleItem: [String: Any] = [
            "materials": ["material_fish": 18, "material_wood": 50],
            "blueprints": ["blueprint_weapon_321": 0],
            "seeds": ["plant_blackrose_seed": 3],
            "itemUnlock": ["plant_pot3"],
            "plants": [["plantName": "plant_cactus", "state": 2, "watered": true, "fertilized": false]],
        ]
        let desEnc = try SaveCrypto.encryptShard(sampleItem, filename: "item_data_8899_.data")
        let desDec = try SaveCrypto.decryptShard(desEnc, filename: "item_data_8899_.data")
        expect((desDec["materials"] as? [String: Any]).flatMap { SaveCrypto.intValue($0["material_fish"]) } == 18, "DES iambo round-trip")

        let aesEnc = try SaveCrypto.encryptShard(sampleItem, filename: "item_data_8899_.data.new")
        expect(aesEnc.count % 16 == 0, "AES-256-CBC block alignment")
        let aesDec = try SaveCrypto.decryptShard(aesEnc, filename: "item_data_8899_.data.new")
        expect((aesDec["materials"] as? [String: Any]).flatMap { SaveCrypto.intValue($0["material_fish"]) } == 18, "AES .data.new round-trip")

        // 2. Test ChineseCatalog
        let stringsURL = URL(fileURLWithPath: CommandLine.arguments[1])
        let cat = ChineseCatalog(url: stringsURL)
        expect(cat.heroName("Knight") == "骑士", "heroName Knight")
        expect(cat.skillName(hero: "Knight", index: 0) == "火力全开", "skillName Knight 0")
        expect(cat.skillName(hero: "ArcaneKnight", index: 2) == "奥术飞弹", "skillName ArcaneKnight 2")
        expect(cat.skinName(hero: "Knight", index: 1) == "精英骑士", "skinName Knight 1")
        expect(cat.entityName("weapon_001") == "P250手枪", "weapon_001")
        expect(cat.petName("Cat") == "阿凉", "petName Cat")
        expect(cat.petName("FishChipKing") == "鱼干之王", "petName FishChipKing")
        expect(cat.petName("MuscleReindeer") == "肌肉驯鹿", "8.9.0 pet MuscleReindeer")
        expect(cat.skillName(hero: "AiGirl", index: 1) == "电磁拦截矩阵", "8.9.0 AiGirl skill 2")
        expect(cat.skinName(hero: "AiGirl", index: 10) == "冰雪诗章·伊甜", "8.9.0 skin AiGirl #10")
        expect(cat.skinName(hero: "TrapMaster", index: 14) == "啸月·白虎", "8.9.0 skin TrapMaster #14")
        expect(cat.skinName(hero: "Shooter", index: 10) == "绝对零度·汉斯", "8.9.0 skin Shooter #10")
        expect(cat.skinName(hero: "Knight", index: 38) == "一车面包骑士", "8.8.0 skin Knight #38")
        expect(cat.skinName(hero: "CostumePrince", index: 16) == "俺的皮套王子", "8.7.0 skin CostumePrince #16")
        expect(cat.skinName(hero: "Mage", index: 33) == "拉长石", "8.8.0 skin Mage #33")
        expect(cat.skinName(hero: "Mage", index: 34) == "法甜车", "8.8.0 skin Mage #34")
        expect(cat.skins.values.reduce(0) { $0 + $1.count } == 815, "total 8.9.0 skins == 815")
        expect(cat.skillRatings.values.reduce(0) { $0 + $1.count } == 105, "total 8.8.0 skill ratings == 105")
        expect(cat.skillRating(hero: "Warliege", index: 2) == "EX", "Warliege skill 3 rating EX")
        expect(cat.skillRating(hero: "CostumePrince", index: 2) == "S+", "CostumePrince skill 3 rating S+")
        expect(cat.skillRating(hero: "Knight", index: 0) == "B", "Knight skill 1 rating B")
        expect(cat.skillRating(hero: "Knight", index: 1) == "D+", "Knight skill 2 rating D+")

        // 3. End-to-end .gamesave load -> per-skill toggle + Battle Pass unlock + material edit -> export & verify
        let uid = "88990011"
        let fullGame: [String: Any] = [
            "gems": 5000,
            "heroUnlock": ["Knight": true, "Ranger": false],
            "heroLevel": ["Knight": 5, "Ranger": 0],
            "heroSkillUnlock": [
                "Knight": [
                    ["Key": 0, "Value": true],
                    ["Key": 1, "Value": true],
                    ["Key": 2, "Value": false],
                ],
                "Ranger": [["Key": 0, "Value": true]],
            ],
            "skinLock": [
                "Knight": [["Key": 0, "Value": 1], ["Key": 1, "Value": 0]],
                "Ranger": [["Key": 0, "Value": 1]],
            ],
            "petUnlock": ["Cat": true, "Dog": false],
            "roomObjectLevel": ["Chest": 2],
        ]
        let bpObj: [String: Any] = [
            "seasonData": [
                ["Key": 10, "Value": ["seasonID": 10, "curLevel": 15, "hasBuy": false]]
            ]
        ]
        let statObj: [String: Any] = [
            "StatisticsData": [
                "WeaponGameStatisticData": [
                    "_weaponUsedTimes": ["weapon_001": 5, "weapon_003": 2]
                ]
            ]
        ]
        let plistObj: [String: Any] = [
            "last_chilly_uid": uid,
            "cloud_save_id": "IOS_\(uid)",
            "OpenRijTest_\(uid)": 1,
            "\(uid)_c0_unlock": true,
            "\(uid)_c0_level": 5,
            "\(uid)_c_Knight_skill_0_unlock": 1,
            "\(uid)_c_Knight_skill_1_unlock": 1,
            "\(uid)_c_Knight_skill_2_unlock": 0,
        ]

        let w1 = ZipWriter()
        let gBytes = try SaveCrypto.encryptGameData(fullGame)
        let itBytes = try SaveCrypto.encryptShard(sampleItem, filename: "item_data_\(uid)_.data.new")
        let bpBytes = try SaveCrypto.encryptShard(bpObj, filename: "bp_data_\(uid)_.data.new")
        let stBytes = try SaveCrypto.encryptShard(statObj, filename: "statistic_\(uid)_.data.new")
        try w1.add(name: "game.data", data: gBytes)
        try w1.add(name: "item_data_\(uid)_.data.new", data: itBytes)
        try w1.add(name: "item_data.data.new", data: itBytes)
        try w1.add(name: "bp_data_\(uid)_.data.new", data: bpBytes)
        try w1.add(name: "bp_data.data.new", data: bpBytes)
        try w1.add(name: "statistic_\(uid)_.data.new", data: stBytes)
        let z1Data = w1.finalize()

        let w2 = ZipWriter()
        let plBytes = try PropertyListSerialization.data(fromPropertyList: plistObj, format: .binary, options: 0)
        let fakeAd1 = Data(repeating: 0xAA, count: 8192)
        try w2.add(name: "Preferences/com.ChillyRoom.DungeonShooter.plist", data: plBytes)
        try w2.add(name: "Caches/csj_rewardfullCaches/CN/ad.mp4", data: fakeAd1, compress: false)
        let z2Data = w2.finalize()

        let w3 = ZipWriter()
        let fakeAd2 = Data(repeating: 0xBB, count: 4096)
        let tinyTmpPlist = Data(repeating: 0x55, count: 160)
        try w3.add(name: "Cache/com.kuaishou.KSCUShortMedia/media/ad.mp4", data: fakeAd2, compress: false)
        try w3.add(name: "kMTS7Rae9cqVU_002.plist", data: tinyTmpPlist, compress: false)
        let z3Data = w3.finalize()

        let manifestFiles: [[String: Any]] = [
            ["path": "Documents/game.data", "size": gBytes.count],
            ["path": "Documents/item_data_\(uid)_.data.new", "size": itBytes.count],
            ["path": "Documents/item_data.data.new", "size": itBytes.count],
            ["path": "Documents/bp_data_\(uid)_.data.new", "size": bpBytes.count],
            ["path": "Documents/bp_data.data.new", "size": bpBytes.count],
            ["path": "Documents/statistic_\(uid)_.data.new", "size": stBytes.count],
            ["path": "Library/Preferences/com.ChillyRoom.DungeonShooter.plist", "size": plBytes.count],
            ["path": "Library/Caches/csj_rewardfullCaches/CN/ad.mp4", "size": fakeAd1.count],
            ["path": "tmp/Cache/com.kuaishou.KSCUShortMedia/media/ad.mp4", "size": fakeAd2.count],
            ["path": "tmp/kMTS7Rae9cqVU_002.plist", "size": tinyTmpPlist.count],
        ]
        let manifestArchives: [[String: Any]] = [
            ["name": "1.zip", "root": "Documents", "size": z1Data.count, "sha256": ""],
            ["name": "2.zip", "root": "Library", "size": z2Data.count, "sha256": ""],
            ["name": "3.zip", "root": "tmp", "size": z3Data.count, "sha256": ""],
        ]
        let manifestObj: [String: Any] = [
            "files": manifestFiles,
            "innerArchives": manifestArchives,
            "rootStatistics": ["Documents": [String: Any](), "Library": [String: Any](), "tmp": [String: Any]()],
        ]
        let mBytes = try JSONSerialization.data(withJSONObject: manifestObj)
        let wOuter = ZipWriter()
        try wOuter.add(name: "manifest.json", data: mBytes, compress: true)
        try wOuter.add(name: "1.zip", data: z1Data, compress: false)
        try wOuter.add(name: "2.zip", data: z2Data, compress: false)
        try wOuter.add(name: "3.zip", data: z3Data, compress: false)
        let gsData = wOuter.finalize()

        let session = try GameSaveEngine.load(archiveData: gsData, fileName: "test.gamesave")
        expect(session.uid == uid, "loaded UID")
        expect(session.useRijNew == true, "detected useRijNew")
        expect(session.cacheFileCount == 2 && session.cacheBytes == Int64(fakeAd1.count + fakeAd2.count), "detected ad caches")
        expect(session.battlePass.latestSeason == 10 && !session.battlePass.latestHasBuy, "loaded battle pass")
        expect(session.materials["material_fish"] == 18, "loaded material_fish")

        var presets = GameSaveEngine.initialPresets(for: session)
        presets.unlockBattlePass = true
        presets.slimAdCaches = true
        var heroes = session.heroes
        heroes[0].skills[1].unlocked = false // 取消 Knight 2技能
        heroes[0].skills[2].unlocked = true  // 解锁 Knight 3技能
        var mats = session.materials
        mats["material_fish"] = 999
        var bps = session.blueprints
        bps["blueprint_weapon_321"] = true

        let out = try GameSaveEngine.applyAndExport(
            session: session,
            presets: presets,
            editedHeroes: heroes,
            editedPets: session.pets,
            editedMaterials: mats,
            editedSeeds: session.seeds,
            editedBlueprints: bps,
            editedItemUnlock: session.itemUnlock,
            editedPlants: session.plants,
            editedRoomLevels: session.roomLevels,
            editedWeaponUsed: session.weaponUsedTimes
        )

        // Verify exported .gamesave
        let reloaded = try GameSaveEngine.load(archiveData: out.data, fileName: out.suggestedFileName)
        expect(reloaded.cacheBytes == 0, "ad caches slimmed to 0 bytes")
        let z3Verify = try ZipReader(data: try ZipReader(data: out.data).read("3.zip"))
        expect(z3Verify.entries.count >= 1, "3.zip keeps >= 1 entry for importer validation")
        expect(reloaded.battlePass.latestHasBuy == true, "battlePass unlocked")
        expect(reloaded.materials["material_fish"] == 999, "material_fish updated")
        expect(reloaded.blueprints["blueprint_weapon_321"] == true, "blueprint unlocked")
        expect(reloaded.weaponUsedTimes["weapon_001"] == 5, "untouched statistic .data.new preserved")
        expect(reloaded.heroes[0].skills[1].unlocked == false, "Knight skill 1 locked")
        expect(reloaded.heroes[0].skills[2].unlocked == true, "Knight skill 2 unlocked")
        expect(SaveCrypto.intValue(reloaded.plistDict["\(uid)_c_Knight_skill_1_unlock"]) == 0, "plist skill 1 = 0")
        expect(SaveCrypto.intValue(reloaded.plistDict["\(uid)_c_Knight_skill_2_unlock"]) == 1, "plist skill 2 = 1")

        // Verify manifest SHA-256 AND exact fileCount / rootStatistics match inner zips (prevents 存档文件数量不一致)
        let outOuter = try ZipReader(data: out.data)
        let outManifest = try JSONSerialization.jsonObject(with: try outOuter.read("manifest.json")) as! [String: Any]
        let archives = outManifest["innerArchives"] as! [[String: Any]]
        let outZ1 = try ZipReader(data: try outOuter.read("1.zip"))
        let outZ2 = try ZipReader(data: try outOuter.read("2.zip"))
        let outZ3 = try ZipReader(data: try outOuter.read("3.zip"))
        let outFiles = outManifest["files"] as! [[String: Any]]
        let expectedTotalCount = outZ1.entries.count + outZ2.entries.count + outZ3.entries.count
        expect(SaveCrypto.intValue(outManifest["fileCount"]) == expectedTotalCount, "manifest.fileCount == exact sum of 1.zip+2.zip+3.zip")
        expect(outFiles.count == expectedTotalCount, "manifest.files.count == exact sum of 1.zip+2.zip+3.zip")
        let rs = outManifest["rootStatistics"] as! [String: [String: Any]]
        expect(SaveCrypto.intValue(rs["Documents"]?["fileCount"]) == outZ1.entries.count, "rootStatistics.Documents.fileCount matches 1.zip")
        expect(SaveCrypto.intValue(rs["Library"]?["fileCount"]) == outZ2.entries.count, "rootStatistics.Library.fileCount matches 2.zip")
        expect(SaveCrypto.intValue(rs["tmp"]?["fileCount"]) == outZ3.entries.count && outZ3.entries.count == 1, "rootStatistics.tmp.fileCount == 1 matching kept 3.zip entry")
        expect(outFiles.contains { ($0["path"] as? String) == "tmp/kMTS7Rae9cqVU_002.plist" }, "kept 3.zip file present in manifest.files")
        for item in archives {
            let name = item["name"] as! String
            let expectedHex = item["sha256"] as! String
            let actualHex = SHA256.hash(data: try outOuter.read(name)).map { String(format: "%02x", $0) }.joined()
            expect(expectedHex == actualHex, "manifest sha256 matches \(name)")
        }

        // Verify ZIP64 extra field (0x0001) reading when 32-bit size fields are 0xFFFFFFFF
        do {
            let payload = Data("hello-zip64-payload".utf8)
            let crc = ZipReader.computeCRC32(payload)
            let nameBytes = Data("1.zip".utf8)
            var z64 = Data()
            func put16(_ v: UInt16) { z64.append(UInt8(v & 0xFF)); z64.append(UInt8(v >> 8)) }
            func put32(_ v: UInt32) { put16(UInt16(v & 0xFFFF)); put16(UInt16(v >> 16)) }
            func put64(_ v: UInt64) { put32(UInt32(v & 0xFFFFFFFF)); put32(UInt32(v >> 32)) }
            // Local file header
            put32(0x04034b50); put16(45); put16(0); put16(0); put16(0); put16(0)
            put32(crc); put32(0xFFFFFFFF); put32(0xFFFFFFFF)
            put16(UInt16(nameBytes.count)); put16(20)
            z64.append(nameBytes)
            put16(0x0001); put16(16); put64(UInt64(payload.count)); put64(UInt64(payload.count))
            z64.append(payload)
            let cdOff = UInt32(z64.count)
            // Central directory header with 0xFFFFFFFF sizes + ZIP64 extra field
            put32(0x02014b50); put16(45); put16(45); put16(0); put16(0); put16(0); put16(0)
            put32(crc); put32(0xFFFFFFFF); put32(0xFFFFFFFF)
            put16(UInt16(nameBytes.count)); put16(20); put16(0); put16(0); put16(0); put32(0); put32(0)
            z64.append(nameBytes)
            put16(0x0001); put16(16); put64(UInt64(payload.count)); put64(UInt64(payload.count))
            let cdSz = UInt32(z64.count) - cdOff
            // EOCD
            put32(0x06054b50); put16(0); put16(0); put16(1); put16(1); put32(cdSz); put32(cdOff); put16(0)
            let zr = try ZipReader(data: z64)
            expect(try zr.read("1.zip") == payload, "ZIP64 0x0001 extra field read")
        }

        // Verify Apple Sign-In PrefixUID detection + shard/plist read/write
        do {
            let appleSub = "000343.05acf86c56c9455481092876f9c401cc.0935"
            let chilly = "237179575"
            let aGame: [String: Any] = [
                "gems": 1000,
                "heroUnlock": ["Knight": true, "Ranger": false],
                "heroLevel": ["Knight": 1, "Ranger": 0],
                "heroSkill": ["Knight": 0, "Ranger": 0],
                "heroSkillUnlock": [
                    "Knight": [["Key": 0, "Value": true], ["Key": 1, "Value": false]],
                    "Ranger": [["Key": 0, "Value": false], ["Key": 1, "Value": false]],
                ],
                "skinLock": [
                    "Knight": [["Key": 0, "Value": 1]],
                    "Ranger": [["Key": 0, "Value": 0]],
                ],
                "petUnlock": ["Cat": true],
                "roomObjectLevel": ["Safe": 0],
            ]
            let aItem: [String: Any] = [
                "materials": ["material_iron": 55],
                "seeds": [:],
                "blueprints": [:],
                "itemUnlock": [],
                "plants": [],
            ]
            let aPlist: [String: Any] = [
                "last_chilly_uid": chilly,
                "last_account_id": chilly,
                "cloudSaveId": "IOS_\(chilly)",
                "OpenRijTest_\(appleSub)": 1,
                "SdkUserCacheV2#1": "{\"Id\":\(chilly),\"Apple\":{\"sub\":\"\(appleSub)\"},\"NativeUserInfo\":{\"type\":\"Apple\",\"id\":\"\(appleSub)\"}}",
                "AccountSaveSettingsIds": "{\"\(appleSub)\":\"\(chilly)\"}",
                "\(appleSub)_c0_unlock": "True",
                "\(appleSub)_c1_unlock": "False",
                "\(appleSub)_gems": 1000,
            ]
            let az1 = ZipWriter()
            try az1.add(name: "game.data", data: try SaveCrypto.encryptGameData(aGame))
            try az1.add(name: "item_data_\(appleSub)_.data.new", data: try SaveCrypto.encryptShard(aItem, filename: "item_data_\(appleSub)_.data.new"))
            let az1Data = az1.finalize()
            let az2 = ZipWriter()
            let aPlData = try PropertyListSerialization.data(fromPropertyList: aPlist, format: .binary, options: 0)
            try az2.add(name: "Preferences/com.ChillyRoom.DungeonShooter.plist", data: aPlData)
            let az2Data = az2.finalize()
            let aManifest: [String: Any] = [
                "fileCount": 3,
                "files": [
                    ["path": "Documents/game.data", "size": 1],
                    ["path": "Documents/item_data_\(appleSub)_.data.new", "size": 1],
                    ["path": "Library/Preferences/com.ChillyRoom.DungeonShooter.plist", "size": aPlData.count],
                ],
                "innerArchives": [
                    ["name": "1.zip", "root": "Documents", "size": az1Data.count, "sha256": ""],
                    ["name": "2.zip", "root": "Library", "size": az2Data.count, "sha256": ""],
                ],
            ]
            let aOuter = ZipWriter()
            try aOuter.add(name: "manifest.json", data: try JSONSerialization.data(withJSONObject: aManifest))
            try aOuter.add(name: "1.zip", data: az1Data, compress: false)
            try aOuter.add(name: "2.zip", data: az2Data, compress: false)
            let aLoaded = try GameSaveEngine.load(archiveData: aOuter.finalize(), fileName: "apple.gamesave")
            expect(aLoaded.uid == appleSub, "Apple prefixUID detected")
            expect(aLoaded.chillyUid == chilly, "Apple chillyUid detected")
            expect(aLoaded.isAppleLogin == true, "isAppleLogin == true")
            expect(aLoaded.displayUID == "\(chilly) (Apple)", "displayUID formatted")
            expect(aLoaded.materials["material_iron"] == 55, "Apple item_data loaded")
            var aMats = aLoaded.materials
            aMats["material_iron"] = 888
            var aHeroes = aLoaded.heroes
            if let rIdx = aHeroes.firstIndex(where: { $0.id == "Ranger" }) {
                aHeroes[rIdx].unlocked = true
            }
            let aPresets = GameSaveEngine.initialPresets(for: aLoaded)
            let aOut = try GameSaveEngine.applyAndExport(
                session: aLoaded,
                presets: aPresets,
                editedHeroes: aHeroes,
                editedPets: aLoaded.pets,
                editedMaterials: aMats,
                editedSeeds: aLoaded.seeds,
                editedBlueprints: aLoaded.blueprints,
                editedItemUnlock: aLoaded.itemUnlock,
                editedPlants: aLoaded.plants,
                editedRoomLevels: aLoaded.roomLevels,
                editedWeaponUsed: aLoaded.weaponUsedTimes
            )
            let aRe = try GameSaveEngine.load(archiveData: aOut.data, fileName: aOut.suggestedFileName)
            expect(aRe.uid == appleSub, "Apple prefixUID preserved after export")
            expect(aRe.materials["material_iron"] == 888, "Apple item_data updated")
            expect((aRe.plistDict["\(appleSub)_c1_unlock"] as? String) == "True", "Apple plist key written with Apple prefix")
            expect(aRe.heroes.first(where: { $0.id == "Ranger" })?.unlocked == true, "Apple Ranger unlocked")
        }

        // 4. Test WikiAssetStore path resolution, derived item routing, and graceful nil fallback
        do {
            let tmpDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("sk_wiki_test_\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: tmpDir) }
            let fm = FileManager.default
            for sub in ["heroes", "skills", "pets", "weapons", "weapon_skins", "items"] {
                try fm.createDirectory(at: tmpDir.appendingPathComponent(sub, isDirectory: true), withIntermediateDirectories: true)
            }
            let dummy = Data([0x52, 0x49, 0x46, 0x46])
            try dummy.write(to: tmpDir.appendingPathComponent("heroes/Knight_0_sprite.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("heroes/Knight_0_art.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("heroes/Knight_12_sprite.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("skills/Knight_0.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("pets/Cat.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("weapons/weapon_001.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("weapon_skins/weapon_001_s_1.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("items/plant_cactus.webp"))
            try dummy.write(to: tmpDir.appendingPathComponent("items/_blueprint_default.webp"))

            let store = WikiAssetStore(rootURL: tmpDir)
            expect(store.hasAssets == true, "WikiAssetStore detects non-empty assets")
            expect(store.heroSpriteURL(hero: "knight", skinIndex: 0)?.lastPathComponent == "Knight_0_sprite.webp", "heroSpriteURL case-insensitive")
            expect(store.heroArtURL(hero: "Knight", skinIndex: 0)?.lastPathComponent == "Knight_0_art.webp", "heroArtURL direct hit")
            expect(store.heroArtURL(hero: "Knight", skinIndex: 999) == nil, "missing skin art returns nil")
            expect(store.skillIconURL(hero: "Knight", skillIndex: 0)?.lastPathComponent == "Knight_0.webp", "skillIconURL hit")
            expect(store.petSpriteURL(petKey: "Cat")?.lastPathComponent == "Cat.webp", "petSpriteURL hit")
            expect(store.weaponSpriteURL(weaponKey: "weapon_1")?.lastPathComponent == "weapon_001.webp", "weapon zero-pad fallback")
            expect(store.weaponSkinSpriteURL(skinID: "weapon_001_s_1", weaponKey: "weapon_001")?.lastPathComponent == "weapon_001_s_1.webp", "weaponSkinSpriteURL direct hit")
            expect(store.weaponSkinSpriteURL(skinID: "weapon_001_s_9", weaponKey: "weapon_001")?.lastPathComponent == "weapon_001.webp", "weaponSkinSpriteURL base fallback")
            expect(store.itemAsset(for: "plant_cactus_seed")?.url.lastPathComponent == "plant_cactus.webp", "seed reuses plant sprite")
            expect(store.itemAsset(for: "material_skin_fragment_c0_s12")?.url.lastPathComponent == "Knight_12_sprite.webp", "skin fragment reuses skin sprite")
            expect(store.itemAsset(for: "blueprint_weapon_001")?.url.lastPathComponent == "weapon_001.webp", "weapon blueprint reuses weapon sprite")
            expect(store.itemAsset(for: "material_skill_Knight_1")?.url.lastPathComponent == "Knight_0.webp", "skill book reuses skill icon")
            expect(store.itemAsset(for: "blueprint_unknown_xyz")?.url.lastPathComponent == "_blueprint_default.webp", "unknown blueprint fallback")
            expect(store.itemAsset(for: "nonexistent_entity") == nil, "unknown entity returns nil")

            let emptyStore = WikiAssetStore(rootURL: tmpDir.appendingPathComponent("missing_dir"))
            expect(emptyStore.hasAssets == false, "empty store reports hasAssets == false")
            expect(emptyStore.heroSpriteURL(hero: "Knight", skinIndex: 0) == nil, "empty store returns nil safely")
        }

        // 5. Test Weapon Skins catalog + weapon_evolution_data round-trip (per-weapon + bulk unlock)
        do {
            expect(cat.weaponSkins.count == 148, "weapon_skins catalog has 148 weapons")
            expect(cat.weaponSkins["weapon_223"]?.count == 3, "weapon_223 has 3 skins")
            expect(cat.weaponSkinLabel("weapon_300_s_1") == "皮肤 1 · 冠军手柄", "8.9.0 weapon skin label")
            let wsUID = "99887766"
            let wsGame: [String: Any] = [
                "gems": 1000,
                "heroUnlock": ["Knight": true],
                "heroLevel": ["Knight": 5],
                "heroSkillUnlock": ["Knight": [["Key": 0, "Value": true]]],
                "skinLock": ["Knight": [["Key": 0, "Value": 1]]],
                "petUnlock": ["Cat": true],
            ]
            let wsEvo: [String: Any] = [
                "weapons": [
                    "weapon_003": [
                        "Name": "weapon_003",
                        "Level": 1,
                        "CurrentSkinIndex": 0,
                        "UnlockedSkins": ["weapon_003_s_1"],
                    ]
                ]
            ]
            let wsPlist: [String: Any] = [
                "last_chilly_uid": wsUID,
                "OpenRijTest_\(wsUID)": 1,
            ]
            let z1w = ZipWriter()
            try z1w.add(name: "game.data", data: try SaveCrypto.encryptGameData(wsGame))
            try z1w.add(name: "weapon_evolution_data_\(wsUID)_.data.new", data: try SaveCrypto.encryptShard(wsEvo, filename: "weapon_evolution_data_\(wsUID)_.data.new"))
            let z1b = z1w.finalize()
            let z2w = ZipWriter()
            let plb = try PropertyListSerialization.data(fromPropertyList: wsPlist, format: .binary, options: 0)
            try z2w.add(name: "Preferences/com.ChillyRoom.DungeonShooter.plist", data: plb)
            let z2b = z2w.finalize()
            let mf: [String: Any] = [
                "fileCount": 3,
                "files": [
                    ["path": "Documents/game.data", "size": 1],
                    ["path": "Documents/weapon_evolution_data_\(wsUID)_.data.new", "size": 1],
                    ["path": "Library/Preferences/com.ChillyRoom.DungeonShooter.plist", "size": plb.count],
                ],
                "innerArchives": [
                    ["name": "1.zip", "root": "Documents", "size": z1b.count, "sha256": ""],
                    ["name": "2.zip", "root": "Library", "size": z2b.count, "sha256": ""],
                ],
            ]
            let outW = ZipWriter()
            try outW.add(name: "manifest.json", data: try JSONSerialization.data(withJSONObject: mf))
            try outW.add(name: "1.zip", data: z1b, compress: false)
            try outW.add(name: "2.zip", data: z2b, compress: false)
            let wsSession = try GameSaveEngine.load(archiveData: outW.finalize(), fileName: "ws.gamesave", weaponSkinsCatalog: cat.weaponSkins)
            expect(wsSession.weaponSkins.count == 148, "session loads all 148 weapon skin entries")
            let w003 = wsSession.weaponSkins.first { $0.weaponKey == "weapon_003" }
            expect(w003?.unlockedSkins == ["weapon_003_s_1"], "weapon_003 existing skin loaded")
            expect(w003?.level == 1, "weapon_003 existing level preserved")

            // Test selective unlock + equip on weapon_223
            var editedWS = wsSession.weaponSkins
            if let idx223 = editedWS.firstIndex(where: { $0.weaponKey == "weapon_223" }) {
                editedWS[idx223].unlockedSkins = ["weapon_223_s_2"]
                editedWS[idx223].currentSkinIndex = 2
            }
            let initP = GameSaveEngine.initialPresets(for: wsSession)
            let patch1 = try GameSaveEngine.applyAndExport(
                session: wsSession,
                presets: initP,
                initialPresets: initP,
                editedHeroes: wsSession.heroes,
                editedPets: wsSession.pets,
                editedMaterials: wsSession.materials,
                editedSeeds: wsSession.seeds,
                editedBlueprints: wsSession.blueprints,
                editedItemUnlock: wsSession.itemUnlock,
                editedPlants: wsSession.plants,
                editedRoomLevels: wsSession.roomLevels,
                editedWeaponUsed: wsSession.weaponUsedTimes,
                editedWeaponSkins: editedWS
            )
            let re1 = try GameSaveEngine.load(archiveData: patch1.data, fileName: patch1.suggestedFileName, weaponSkinsCatalog: cat.weaponSkins)
            let w223Re = re1.weaponSkins.first { $0.weaponKey == "weapon_223" }
            expect(w223Re?.unlockedSkins == ["weapon_223_s_2"], "weapon_223 skin unlocked round-trip")
            expect(w223Re?.currentSkinIndex == 2, "weapon_223 currentSkinIndex equipped round-trip")
            expect(re1.weaponSkins.first { $0.weaponKey == "weapon_003" }?.level == 1, "weapon_003 level untouched")

            // Test bulk allWeaponSkins preset
            var bulkP = initP
            bulkP.allWeaponSkins = true
            let patch2 = try GameSaveEngine.applyAndExport(
                session: wsSession,
                presets: bulkP,
                initialPresets: initP,
                editedHeroes: wsSession.heroes,
                editedPets: wsSession.pets,
                editedMaterials: wsSession.materials,
                editedSeeds: wsSession.seeds,
                editedBlueprints: wsSession.blueprints,
                editedItemUnlock: wsSession.itemUnlock,
                editedPlants: wsSession.plants,
                editedRoomLevels: wsSession.roomLevels,
                editedWeaponUsed: wsSession.weaponUsedTimes,
                editedWeaponSkins: wsSession.weaponSkins
            )
            let re2 = try GameSaveEngine.load(archiveData: patch2.data, fileName: patch2.suggestedFileName, weaponSkinsCatalog: cat.weaponSkins)
            let totalUnlocked = re2.weaponSkins.reduce(0) { $0 + $1.unlockedSkins.count }
            expect(totalUnlocked == 152, "bulk allWeaponSkins unlocks all 152 weapon skins (got \(totalUnlocked))")
            expect(GameSaveEngine.initialPresets(for: re2).allWeaponSkins == true, "initialPresets detects allWeaponSkins")
        }

        // 6. Test Season Coin edit + cumulativeCoinCount & gainedCoinInSeason consistency sync
        do {
            let sUID = "55443322"
            let sGame: [String: Any] = [
                "gems": 1000,
                "heroUnlock": ["Knight": true],
                "heroLevel": ["Knight": 5],
                "heroSkillUnlock": ["Knight": [["Key": 0, "Value": true]]],
                "skinLock": ["Knight": [["Key": 0, "Value": 1]]],
                "petUnlock": ["Cat": true],
            ]
            let sSeason: [String: Any] = [
                "coin": 2824,
                "gainedCoinToday": 31,
                "gainedCoinThisWeek": 31,
                "cumulativeCoinCount": 26304,
                "gainedCoinInSeason": ["Escape": 26304],
            ]
            let sPlist: [String: Any] = [
                "last_chilly_uid": sUID,
                "OpenRijTest_\(sUID)": 1,
            ]
            let z1w = ZipWriter()
            try z1w.add(name: "game.data", data: try SaveCrypto.encryptGameData(sGame))
            try z1w.add(name: "season_data_\(sUID)_.data.new", data: try SaveCrypto.encryptShard(sSeason, filename: "season_data_\(sUID)_.data.new"))
            let z1b = z1w.finalize()
            let z2w = ZipWriter()
            let plb = try PropertyListSerialization.data(fromPropertyList: sPlist, format: .binary, options: 0)
            try z2w.add(name: "Preferences/com.ChillyRoom.DungeonShooter.plist", data: plb)
            let z2b = z2w.finalize()
            let mf: [String: Any] = [
                "fileCount": 3,
                "files": [
                    ["path": "Documents/game.data", "size": 1],
                    ["path": "Documents/season_data_\(sUID)_.data.new", "size": 1],
                    ["path": "Library/Preferences/com.ChillyRoom.DungeonShooter.plist", "size": plb.count],
                ],
                "innerArchives": [
                    ["name": "1.zip", "root": "Documents", "size": z1b.count, "sha256": ""],
                    ["name": "2.zip", "root": "Library", "size": z2b.count, "sha256": ""],
                ],
            ]
            let outW = ZipWriter()
            try outW.add(name: "manifest.json", data: try JSONSerialization.data(withJSONObject: mf))
            try outW.add(name: "1.zip", data: z1b, compress: false)
            try outW.add(name: "2.zip", data: z2b, compress: false)
            let sSession = try GameSaveEngine.load(archiveData: outW.finalize(), fileName: "season.gamesave", weaponSkinsCatalog: cat.weaponSkins)
            expect(sSession.seasonLoaded == true, "season_data loaded")
            expect(sSession.seasonCoin == 2824, "seasonCoin == 2824")

            let initP = GameSaveEngine.initialPresets(for: sSession)
            let sPatch = try GameSaveEngine.applyAndExport(
                session: sSession,
                presets: initP,
                initialPresets: initP,
                editedHeroes: sSession.heroes,
                editedPets: sSession.pets,
                editedMaterials: sSession.materials,
                editedSeeds: sSession.seeds,
                editedBlueprints: sSession.blueprints,
                editedItemUnlock: sSession.itemUnlock,
                editedPlants: sSession.plants,
                editedRoomLevels: sSession.roomLevels,
                editedWeaponUsed: sSession.weaponUsedTimes,
                editedWeaponSkins: sSession.weaponSkins,
                editedSeasonCoin: 50000
            )
            let sRe = try GameSaveEngine.load(archiveData: sPatch.data, fileName: sPatch.suggestedFileName, weaponSkinsCatalog: cat.weaponSkins)
            expect(sRe.seasonCoin == 50000, "seasonCoin updated to 50000")
            let expectedCum = 26304 + (50000 - 2824)
            expect(SaveCrypto.intValue(sRe.seasonDict?["cumulativeCoinCount"]) == expectedCum, "cumulativeCoinCount synced (\(expectedCum))")
            let gainedEsc = (sRe.seasonDict?["gainedCoinInSeason"] as? [String: Any]).flatMap { SaveCrypto.intValue($0["Escape"]) }
            expect(gainedEsc == expectedCum, "gainedCoinInSeason.Escape synced (\(expectedCum))")
            expect(SaveCrypto.intValue(sRe.seasonDict?["gainedCoinToday"]) == 31, "gainedCoinToday preserved unchanged (31)")
            expect(SaveCrypto.intValue(sRe.seasonDict?["gainedCoinThisWeek"]) == 31, "gainedCoinThisWeek preserved unchanged (31)")
        }

        print("ALL SWIFT CORE TESTS PASSED!")
    }
}
