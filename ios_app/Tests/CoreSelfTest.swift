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
        try w2.add(name: "Preferences/com.ChillyRoom.DungeonShooter.plist", data: plBytes)
        let z2Data = w2.finalize()

        let manifestObj: [String: Any] = [
            "files": [
                ["path": "Documents/game.data", "size": gBytes.count],
                ["path": "Documents/item_data_\(uid)_.data.new", "size": itBytes.count],
                ["path": "Documents/bp_data_\(uid)_.data.new", "size": bpBytes.count],
                ["path": "Documents/statistic_\(uid)_.data.new", "size": stBytes.count],
                ["path": "Library/Preferences/com.ChillyRoom.DungeonShooter.plist", "size": plBytes.count],
            ],
            "innerArchives": [
                ["name": "1.zip", "size": z1Data.count, "sha256": ""],
                ["name": "2.zip", "size": z2Data.count, "sha256": ""],
            ],
            "rootStatistics": ["Documents": [:], "Library": [:]],
        ]
        let mBytes = try JSONSerialization.data(withJSONObject: manifestObj)
        let wOuter = ZipWriter()
        try wOuter.add(name: "manifest.json", data: mBytes, compress: true)
        try wOuter.add(name: "1.zip", data: z1Data, compress: false)
        try wOuter.add(name: "2.zip", data: z2Data, compress: false)
        let gsData = wOuter.finalize()

        let session = try GameSaveEngine.load(archiveData: gsData, fileName: "test.gamesave")
        expect(session.uid == uid, "loaded UID")
        expect(session.useRijNew == true, "detected useRijNew")
        expect(session.battlePass.latestSeason == 10 && !session.battlePass.latestHasBuy, "loaded battle pass")
        expect(session.materials["material_fish"] == 18, "loaded material_fish")

        var presets = PresetOptions()
        presets.unlockBattlePass = true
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
        expect(reloaded.battlePass.latestHasBuy == true, "battlePass unlocked")
        expect(reloaded.materials["material_fish"] == 999, "material_fish updated")
        expect(reloaded.blueprints["blueprint_weapon_321"] == true, "blueprint unlocked")
        expect(reloaded.weaponUsedTimes["weapon_001"] == 5, "untouched statistic .data.new preserved")
        expect(reloaded.heroes[0].skills[1].unlocked == false, "Knight skill 1 locked")
        expect(reloaded.heroes[0].skills[2].unlocked == true, "Knight skill 2 unlocked")
        expect(SaveCrypto.intValue(reloaded.plistDict["\(uid)_c_Knight_skill_1_unlock"]) == 0, "plist skill 1 = 0")
        expect(SaveCrypto.intValue(reloaded.plistDict["\(uid)_c_Knight_skill_2_unlock"]) == 1, "plist skill 2 = 1")

        // Verify manifest SHA-256 matches 1.zip and 2.zip
        let outOuter = try ZipReader(data: out.data)
        let outManifest = try JSONSerialization.jsonObject(with: try outOuter.read("manifest.json")) as! [String: Any]
        let archives = outManifest["innerArchives"] as! [[String: Any]]
        for item in archives {
            let name = item["name"] as! String
            let expectedHex = item["sha256"] as! String
            let actualHex = SHA256.hash(data: try outOuter.read(name)).map { String(format: "%02x", $0) }.joined()
            expect(expectedHex == actualHex, "manifest sha256 matches \(name)")
        }

        print("ALL SWIFT CORE TESTS PASSED!")
    }
}
