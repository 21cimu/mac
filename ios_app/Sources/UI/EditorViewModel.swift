import Foundation
import SwiftUI
import UniformTypeIdentifiers
import UIKit

public extension UTType {
    static let gamesave = UTType(filenameExtension: "gamesave", conformingTo: .data) ?? .data
}

public struct GameSaveExportDocument: FileDocument {
    public static var readableContentTypes: [UTType] { [.gamesave, .data] }
    public var data: Data

    public init(data: Data) {
        self.data = data
    }

    public init(configuration: ReadConfiguration) throws {
        self.data = configuration.file.regularFileContents ?? Data()
    }

    public func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

@MainActor
public final class EditorViewModel: ObservableObject {
    @Published public var session: LoadedSaveSession?
    @Published public var isBusy: Bool = false
    @Published public var busyMessage: String = ""

    // 一键预设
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

    // 导出与日志
    @Published public var logs: [String] = []
    @Published public var alertTitle: String = ""
    @Published public var alertMessage: String = ""
    @Published public var showAlert: Bool = false

    @Published public var exportFileURL: URL?
    @Published public var exportFileName: String = ""
    @Published public var showExporter: Bool = false
    @Published public var showShareSheet: Bool = false
    @Published public var localFiles: [URL] = []

    public init() {
        refreshLocalFiles()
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
        presets = PresetOptions()
        heroes = s.heroes
        pets = s.pets
        materials = s.materials
        seeds = s.seeds
        blueprints = s.blueprints
        itemUnlock = s.itemUnlock
        plants = s.plants
        roomLevels = s.roomLevels
        weaponUsedTimes = s.weaponUsedTimes

        var lines: [String] = [
            "已载入：\(s.fileName)",
            "账号 UID：\(s.uid) · 格式：\(s.useRijNew ? "新版 .data.new" : "旧版 .data")",
            "角色 \(s.heroes.count) · 宠物 \(s.pets.count) · 材料 \(s.materials.count) · 蓝图 \(s.blueprints.count) · 武器 \(s.weaponUsedTimes.count)",
        ]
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

    public func setAllHeroSkills(heroIndex: Int, unlocked: Bool) {
        guard heroes.indices.contains(heroIndex) else { return }
        for i in heroes[heroIndex].skills.indices {
            heroes[heroIndex].skills[i].unlocked = unlocked
        }
        hapticLight()
    }

    public func setAllHeroSkins(heroIndex: Int, owned: Bool) {
        guard heroes.indices.contains(heroIndex) else { return }
        for i in heroes[heroIndex].skins.indices {
            heroes[heroIndex].skins[i].owned = owned
        }
        hapticLight()
    }

    public func pendingChangeCount() -> Int {
        guard let s = session else { return 0 }
        var count = 0
        if presets.allCharacters { count += 1 }
        if presets.allSkins { count += 1 }
        if presets.allPets { count += 1 }
        if presets.plantPots { count += 1 }
        if presets.weaponForgePlus8 { count += 1 }
        if presets.unlockBattlePass { count += 1 }

        if !presets.allCharacters {
            let origMap = Dictionary(uniqueKeysWithValues: s.heroes.map { ($0.name, $0) })
            for h in heroes {
                guard let o = origMap[h.name] else { continue }
                if h.unlocked != o.unlocked { count += 1 }
                if h.level != o.level { count += 1 }
                let os = Dictionary(uniqueKeysWithValues: o.skills.map { ($0.key, $0.unlocked) })
                count += h.skills.filter { $0.unlocked != (os[$0.key] ?? false) }.count
            }
        }
        if !presets.allSkins {
            let origMap = Dictionary(uniqueKeysWithValues: s.heroes.map { ($0.name, $0) })
            for h in heroes {
                guard let o = origMap[h.name] else { continue }
                let os = Dictionary(uniqueKeysWithValues: o.skins.map { ($0.key, $0.owned) })
                count += h.skins.filter { $0.owned != (os[$0.key] ?? false) }.count
            }
        }
        if !presets.allPets {
            count += pets.filter { s.pets[$0.key] != $0.value }.count
        }
        count += materials.filter { s.materials[$0.key] != $0.value }.count
        count += seeds.filter { s.seeds[$0.key] != $0.value }.count
        count += blueprints.filter { s.blueprints[$0.key] != $0.value }.count
        count += weaponUsedTimes.filter { s.weaponUsedTimes[$0.key] != $0.value }.count
        count += roomLevels.filter { s.roomLevels[$0.key] != $0.value }.count
        if itemUnlock != s.itemUnlock { count += 1 }
        if zip(plants, s.plants).contains(where: { $0.plantName != $1.plantName || $0.state != $1.state || $0.watered != $1.watered || $0.fertilized != $1.fertilized }) {
            count += 1
        }
        return count
    }

    public func exportPatchedSave() {
        guard let s = session else {
            presentError("未载入存档", "请先选择一个 .gamesave 存档包")
            return
        }
        isBusy = true
        busyMessage = "正在写入并重新校验 .gamesave…"
        let p = presets
        let h = heroes
        let pe = pets
        let m = materials
        let sd = seeds
        let bp = blueprints
        let iu = itemUnlock
        let pl = plants
        let rl = roomLevels
        let wu = weaponUsedTimes

        Task {
            do {
                let output = try await Task.detached(priority: .userInitiated) {
                    try GameSaveEngine.applyAndExport(
                        session: s,
                        presets: p,
                        editedHeroes: h,
                        editedPets: pe,
                        editedMaterials: m,
                        editedSeeds: sd,
                        editedBlueprints: bp,
                        editedItemUnlock: iu,
                        editedPlants: pl,
                        editedRoomLevels: rl,
                        editedWeaponUsed: wu
                    )
                }.value

                // 写入 App Documents 目录（方便「文件」App 直接看到与导出）
                let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                let destURL = docs.appendingPathComponent(output.suggestedFileName)
                try output.data.write(to: destURL, options: .atomic)
                refreshLocalFiles()

                logs.append(contentsOf: ["", "--- 导出完成 ---"] + output.logLines)
                exportFileURL = destURL
                exportFileName = output.suggestedFileName
                showExporter = true
                hapticSuccess()
            } catch {
                presentError("导出失败", error.localizedDescription)
            }
            isBusy = false
            busyMessage = ""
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
