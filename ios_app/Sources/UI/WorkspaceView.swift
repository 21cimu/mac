import SwiftUI

public struct WorkspaceView: View {
    @ObservedObject var vm: EditorViewModel
    let onPickFile: () -> Void
    @State private var showSeasonCoinSheet: Bool = false

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                ScrollView {
                    VStack(spacing: 16) {
                        headerCard
                        if !vm.localFiles.isEmpty {
                            localFilesCard
                        }
                        if let s = vm.session {
                            metricsGrid(s)
                            if s.seasonLoaded {
                                seasonCoinCard(s)
                            }
                            presetsCard(s)
                            exportCard
                        } else {
                            emptyGuideCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 32)
                }
            }
            .navigationTitle("元气改档")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onPickFile) {
                        Label("打开包", systemImage: "folder.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $showSeasonCoinSheet) {
                QuantityEditorSheet(
                    title: "赛季币",
                    rawKey: "season_data.coin",
                    initialValue: vm.seasonCoin,
                    iconURL: nil,
                    fallbackSystemImage: "dollarsign.circle.fill",
                    maxValue: GameSaveEngine.maxSeasonCoin,
                    quickValues: [10000, 50000, 99999, 200000]
                ) { newVal in
                    vm.seasonCoin = newVal
                    vm.hapticLight()
                }
                .presentationDetents([.medium])
            }
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [GlassPalette.accent, GlassPalette.accentBright],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 50, height: 50)
                    Image(systemName: vm.session == nil ? "archivebox" : "checkmark.seal.fill")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(.white)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(vm.session?.fileName ?? "尚未载入存档包")
                        .font(.headline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let s = vm.session {
                        HStack(spacing: 6) {
                            GlassBadge("UID \(s.displayUID)", tint: GlassPalette.accent)
                            GlassBadge(s.useRijNew ? "新版加密" : "旧版格式", tint: s.useRijNew ? GlassPalette.okGreen : .secondary)
                        }
                    } else {
                        Text("选择游戏导出的 .gamesave 即可离线修改")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                Button(action: onPickFile) {
                    HStack(spacing: 6) {
                        Image(systemName: "doc.badge.plus")
                        Text(vm.session == nil ? "选择 .gamesave 存档包" : "切换存档包")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(LiquidGlassButtonStyle(prominent: vm.session == nil))

                if vm.session != nil && vm.pendingChangeCount() > 0 {
                    Button {
                        vm.resetEdits()
                    } label: {
                        Image(systemName: "arrow.counterclockwise")
                    }
                    .buttonStyle(LiquidGlassButtonStyle(prominent: false))
                    .accessibilityLabel("重置修改")
                }
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 24, tint: GlassPalette.accent)
    }

    @ViewBuilder
    private func metricsGrid(_ s: LoadedSaveSession) -> some View {
        let unlockedHeroes = vm.heroes.filter(\.unlocked).count
        let ownedSkins = vm.heroes.reduce(0) { $0 + $1.skins.filter(\.owned).count }
        let totalSkins = vm.heroes.reduce(0) { $0 + $1.skins.count }
        let unlockedPets = vm.pets.values.filter { $0 }.count
        let bpText: String = {
            if !s.battlePass.loaded { return "未检测到" }
            let buy = vm.presets.unlockBattlePass
            if let sid = s.battlePass.latestSeason {
                return "第\(sid)期 · \(buy ? "已开通" : "未开通")"
            }
            return buy ? "已开通" : "未开通"
        }()

        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            GlassMetricPill(title: "角色", value: "\(unlockedHeroes)/\(vm.heroes.count)", icon: "person.3.fill", tint: GlassPalette.accent)
            GlassMetricPill(title: "皮肤", value: "\(ownedSkins)/\(totalSkins)", icon: "sparkles", tint: Color.purple)
            GlassMetricPill(title: "训练补给", value: bpText, icon: "crown.fill", tint: GlassPalette.warmAmber)
            GlassMetricPill(title: "宠物", value: "\(unlockedPets)/\(vm.pets.count)", icon: "pawprint.fill", tint: GlassPalette.okGreen)
            GlassMetricPill(title: "材料 / 蓝图", value: "\(vm.materials.count) / \(vm.blueprints.values.filter { $0 }.count)", icon: "shippingbox.fill", tint: Color.blue)
            GlassMetricPill(title: "宝石（只读）", value: s.gemsGame.map(String.init) ?? "—", icon: "diamond.fill", tint: Color.cyan)
        }
    }

    @ViewBuilder
    private func seasonCoinCard(_ s: LoadedSaveSession) -> some View {
        let changed = (vm.seasonCoin != s.seasonCoin)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(GlassPalette.warmAmber.opacity(0.18))
                        .frame(width: 42, height: 42)
                    Image(systemName: "dollarsign.circle.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(GlassPalette.warmAmber)
                }
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("赛季币")
                            .font(.headline)
                        if changed {
                            GlassBadge("\(s.seasonCoin) → \(vm.seasonCoin)", tint: GlassPalette.okGreen)
                        } else {
                            GlassBadge("\(vm.seasonCoin)", tint: GlassPalette.warmAmber)
                        }
                    }
                    Text("同步历史累计且保持今日/本周获取量原值不变，建议 ≤10 万并先断网核对")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    showSeasonCoinSheet = true
                } label: {
                    Label("自定义", systemImage: "pencil")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LiquidGlassButtonStyle(prominent: false, tint: GlassPalette.warmAmber))
            }

            HStack(spacing: 8) {
                seasonQuickButton("+1万") {
                    vm.seasonCoin = min(GameSaveEngine.maxSeasonCoin, vm.seasonCoin + 10_000)
                    vm.hapticLight()
                }
                seasonQuickButton("50000") {
                    vm.seasonCoin = 50_000
                    vm.hapticLight()
                }
                seasonQuickButton("99999") {
                    vm.seasonCoin = 99_999
                    vm.hapticLight()
                }
                if changed {
                    seasonQuickButton("还原") {
                        vm.seasonCoin = s.seasonCoin
                        vm.hapticLight()
                    }
                }
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 22, tint: GlassPalette.warmAmber)
    }

    private func seasonQuickButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(LiquidGlassButtonStyle(prominent: false, tint: GlassPalette.warmAmber))
    }

    @ViewBuilder
    private func presetsCard(_ s: LoadedSaveSession) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("一键预设", systemImage: "wand.and.stars")
                    .font(.headline)
                Spacer()
                Text("与细调互斥时一键优先")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                presetRow(
                    title: "开通高级训练补给（战令）",
                    subtitle: !s.battlePass.loaded
                        ? "当前包内未找到 bp_data 分片"
                        : (s.battlePass.latestHasBuy ? "当前存档已开通（可关闭或保持开启）" : "修改 bp_data hasBuy = true，本地立即生效"),
                    icon: "crown.fill",
                    tint: GlassPalette.warmAmber,
                    isOn: $vm.presets.unlockBattlePass
                )
                .disabled(!s.battlePass.loaded)

                Divider().opacity(0.35)

                presetRow(
                    title: "全角色解锁 + 升级 + 全技能",
                    subtitle: "全部角色解锁、技能全开并升至目标等级",
                    icon: "person.crop.circle.badge.checkmark",
                    tint: GlassPalette.accent,
                    isOn: $vm.presets.allCharacters
                )

                if vm.presets.allCharacters {
                    Stepper(value: $vm.presets.targetLevel, in: 1...15) {
                        HStack {
                            Text("一键目标等级")
                                .font(.subheadline)
                            Spacer()
                            GlassBadge("Lv.\(vm.presets.targetLevel)", tint: GlassPalette.accent)
                        }
                    }
                    .padding(.leading, 34)
                }

                Divider().opacity(0.35)

                presetRow(
                    title: "全皮肤解锁",
                    subtitle: "解锁全部角色的已有皮肤槽位",
                    icon: "sparkles",
                    tint: .purple,
                    isOn: $vm.presets.allSkins
                )

                Divider().opacity(0.35)

                presetRow(
                    title: "全宠物解锁",
                    subtitle: "同步写入主存档与配置表",
                    icon: "pawprint.fill",
                    tint: GlassPalette.okGreen,
                    isOn: $vm.presets.allPets
                )

                Divider().opacity(0.35)

                presetRow(
                    title: "花圃槽位 3~7 解锁",
                    subtitle: vm.initialPresets.plantPots ? "当前存档已全部解锁（与花圃页实时同步）" : "自动补齐 plant_pot3 ~ plant_pot7",
                    icon: "leaf.fill",
                    tint: .green,
                    isOn: Binding(
                        get: { vm.presets.plantPots },
                        set: { vm.setPlantPotsPreset($0) }
                    )
                )

                Divider().opacity(0.35)

                presetRow(
                    title: "常规武器锻造（获取次数 +8）",
                    subtitle: "已有武器统计次数统一 +8，快速满足锻造门槛",
                    icon: "hammer.fill",
                    tint: .orange,
                    isOn: $vm.presets.weaponForgePlus8
                )

                Divider().opacity(0.35)

                let totalWeaponSkins = vm.weaponSkins.reduce(0) { $0 + $1.availableSkins.count }
                presetRow(
                    title: "全武器皮肤解锁",
                    subtitle: vm.initialPresets.allWeaponSkins
                        ? "当前存档已解锁全部已知武器皮肤（\(totalWeaponSkins) 款）"
                        : "写入 weapon_evolution_data，解锁全部 \(totalWeaponSkins) 款武器皮肤",
                    icon: "paintbrush.fill",
                    tint: .pink,
                    isOn: $vm.presets.allWeaponSkins
                )
                .disabled(vm.weaponSkins.isEmpty)

                Divider().opacity(0.35)

                let cacheStr = ByteCountFormatter.string(fromByteCount: s.cacheBytes, countStyle: .file)
                presetRow(
                    title: "导出时清理广告缓存瘦身",
                    subtitle: s.cacheFileCount > 0
                        ? "清理 Library/Caches 与 tmp（\(s.cacheFileCount) 个文件，约释放 \(cacheStr)），不影响存档与账号"
                        : "当前存档包已很精简，无多余广告缓存",
                    icon: "trash.slash.fill",
                    tint: .teal,
                    isOn: $vm.presets.slimAdCaches
                )
                .disabled(s.cacheFileCount == 0)
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 24)
    }

    private func presetRow(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.medium))
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .tint(tint)
    }

    private var exportCard: some View {
        let count = vm.pendingChangeCount()
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("写出新 .gamesave 存档包")
                        .font(.headline)
                    Text(count > 0 ? "已检测到 \(count) 项修改，保留未改分片与原账号外壳" : "可在上方一键预设，或去下方各页签细调后再导出")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if count > 0 {
                    GlassBadge("\(count) 项待写", tint: GlassPalette.okGreen)
                }
            }

            Button {
                vm.exportPatchedSave()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "square.and.arrow.up.fill")
                    Text("应用修改并导出 .gamesave")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(LiquidGlassButtonStyle(prominent: true, tint: GlassPalette.accent))
            .disabled(count == 0 || vm.isBusy)
            .opacity(count == 0 ? 0.55 : 1)

            if vm.exportFileURL != nil {
                Button {
                    vm.shareLastExport()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "paperplane.fill")
                        Text("分享最近导出的 \(vm.exportFileName)")
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(LiquidGlassButtonStyle(prominent: false))
            }
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 24, tint: GlassPalette.accentBright)
    }

    private var localFilesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("本机目录存档（我的 iPhone → 元气改档）", systemImage: "folder.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(GlassPalette.accent)
                Spacer()
                Button {
                    vm.refreshLocalFiles()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption)
                }
            }
            ForEach(vm.localFiles.prefix(6), id: \.self) { url in
                Button {
                    vm.loadFromURL(url)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "archivebox.fill")
                            .foregroundStyle(GlassPalette.accent)
                        Text(url.lastPathComponent)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer()
                        Text("载入")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GlassPalette.accent)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.04)))
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .liquidGlassCard(cornerRadius: 20)
    }

    private var emptyGuideCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("使用流程（纯本机离线）", systemImage: "info.circle.fill")
                .font(.headline)
                .foregroundStyle(GlassPalette.accent)

            guideStep("1", "游戏内导出存档", "在元气骑士里用存档工具导出 .gamesave 到「文件」App。")
            guideStep("2", "在本软件打开修改", "点上方「选择 .gamesave 存档包」，支持角色/技能/皮肤单项勾选、材料蓝图武器、开通高级训练补给。")
            guideStep("3", "导出新包并导入游戏", "点「导出 .gamesave」存回「文件」App，回到游戏导入后建议先断网进游戏确认。")
        }
        .padding(18)
        .liquidGlassCard(cornerRadius: 24)
    }

    private func guideStep(_ num: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(num)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(GlassPalette.accent.gradient))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
