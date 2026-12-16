import SwiftUI

public struct ItemsView: View {
    enum SubTab: String, CaseIterable, Identifiable {
        case materials = "材料"
        case seeds = "种子"
        case blueprints = "蓝图"
        var id: String { rawValue }
    }

    @ObservedObject var vm: EditorViewModel
    @State private var tab: SubTab = .materials
    @State private var query: String = ""
    @State private var editingTarget: QuantityEditItem?

    struct QuantityEditItem: Identifiable {
        let key: String
        let title: String
        let isSeed: Bool
        let currentValue: Int
        var id: String { "\(isSeed)-\(key)" }
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                if vm.session == nil {
                    EmptySavePlaceholder()
                } else {
                    VStack(spacing: 10) {
                        Picker("分类", selection: $tab) {
                            ForEach(SubTab.allCases) { t in
                                Text(t.rawValue).tag(t)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)

                        if tab == .materials {
                            HStack(spacing: 10) {
                                Button {
                                    vm.fillGardenMaterials99999()
                                } label: {
                                    Label("花园五件套 → 99999", systemImage: "leaf.fill")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(LiquidGlassButtonStyle(prominent: false))

                                Spacer()
                                Text("共 \(filteredMaterialKeys.count) 项")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 16)
                        }

                        ScrollView {
                            LazyVStack(spacing: 10) {
                                switch tab {
                                case .materials:
                                    ForEach(filteredMaterialKeys, id: \.self) { key in
                                        quantityRow(key: key, value: vm.materials[key] ?? 0, isSeed: false)
                                    }
                                case .seeds:
                                    ForEach(filteredSeedKeys, id: \.self) { key in
                                        quantityRow(key: key, value: vm.seeds[key] ?? 0, isSeed: true)
                                    }
                                case .blueprints:
                                    ForEach(filteredBlueprintKeys, id: \.self) { key in
                                        blueprintRow(key: key)
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 24)
                        }
                    }
                }
            }
            .navigationTitle("材料 · 种子 · 蓝图")
            .searchable(text: $query, prompt: "筛选名称或键名…")
            .sheet(item: $editingTarget) { item in
                let match = WikiAssetStore.shared.itemAsset(for: item.key)
                QuantityEditorSheet(
                    title: item.title,
                    rawKey: item.key,
                    initialValue: item.currentValue,
                    iconURL: match?.url,
                    fallbackSystemImage: item.isSeed ? "leaf.fill" : "cube.fill"
                ) { newValue in
                    if item.isSeed {
                        vm.seeds[item.key] = newValue
                    } else {
                        vm.materials[item.key] = newValue
                    }
                    vm.hapticLight()
                }
                .presentationDetents([.medium])
            }
        }
    }

    private var filteredMaterialKeys: [String] {
        filterKeys(Array(vm.materials.keys))
    }

    private var filteredSeedKeys: [String] {
        filterKeys(Array(vm.seeds.keys))
    }

    private var filteredBlueprintKeys: [String] {
        filterKeys(Array(vm.blueprints.keys))
    }

    private func filterKeys(_ keys: [String]) -> [String] {
        let cat = ChineseCatalog.shared
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return keys.filter { k in
            guard !q.isEmpty else { return true }
            return k.lowercased().contains(q) || cat.entityName(k).lowercased().contains(q)
        }.sorted { cat.entityName($0) < cat.entityName($1) }
    }

    private func quantityRow(key: String, value: Int, isSeed: Bool) -> some View {
        let title = ChineseCatalog.shared.entityName(key)
        let encoded = GameSaveEngine.isEncodedQuantity(value)
        let match = WikiAssetStore.shared.itemAsset(for: key)
        return Button {
            editingTarget = QuantityEditItem(key: key, title: title, isSeed: isSeed, currentValue: value)
        } label: {
            HStack(spacing: 12) {
                WikiThumbnailView(
                    url: match?.url,
                    isPixelArt: match?.isPixelArt ?? true,
                    fallbackSystemImage: isSeed ? "leaf.fill" : "cube.fill",
                    fallbackTint: encoded ? GlassPalette.warmAmber : (isSeed ? GlassPalette.okGreen : GlassPalette.accent),
                    size: 38,
                    cornerRadius: 10,
                    badgeSystemImage: match?.badgeIcon
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    if encoded {
                        Text("⚠ 编码值（≈10000），修改请谨慎")
                            .font(.caption2)
                            .foregroundStyle(GlassPalette.warmAmber)
                    }
                }
                Spacer()
                GlassBadge("\(value)", tint: encoded ? GlassPalette.warmAmber : GlassPalette.accent)
                Image(systemName: "pencil")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 13)
            .liquidGlassCard(cornerRadius: 18, tint: encoded ? GlassPalette.warmAmber : nil)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func blueprintRow(key: String) -> some View {
        let title = ChineseCatalog.shared.entityName(key)
        let match = WikiAssetStore.shared.itemAsset(for: key)
        let binding = Binding<Bool>(
            get: { vm.blueprints[key] ?? false },
            set: { vm.blueprints[key] = $0 }
        )
        return Toggle(isOn: binding) {
            HStack(spacing: 10) {
                WikiThumbnailView(
                    url: match?.url,
                    isPixelArt: match?.isPixelArt ?? true,
                    fallbackSystemImage: "doc.text.fill",
                    fallbackTint: GlassPalette.accent,
                    size: 36,
                    cornerRadius: 10,
                    badgeSystemImage: match?.badgeIcon,
                    dimmed: !(vm.blueprints[key] ?? false)
                )
                Text(title)
                    .font(.subheadline.weight(.medium))
            }
        }
        .tint(GlassPalette.accent)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .liquidGlassCard(cornerRadius: 18)
    }
}

public struct QuantityEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let rawKey: String
    let initialValue: Int
    let iconURL: URL?
    let fallbackSystemImage: String
    let maxValue: Int
    let quickValues: [Int]
    let onSave: (Int) -> Void

    @State private var textValue: String = ""

    public init(
        title: String,
        rawKey: String,
        initialValue: Int,
        iconURL: URL? = nil,
        fallbackSystemImage: String = "cube.fill",
        maxValue: Int = GameSaveEngine.maxQuantity,
        quickValues: [Int] = [0, 999, 9999, 99999],
        onSave: @escaping (Int) -> Void
    ) {
        self.title = title
        self.rawKey = rawKey
        self.initialValue = initialValue
        self.iconURL = iconURL
        self.fallbackSystemImage = fallbackSystemImage
        self.maxValue = maxValue
        self.quickValues = quickValues
        self.onSave = onSave
        _textValue = State(initialValue: String(initialValue))
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                VStack(spacing: 18) {
                    HStack(spacing: 12) {
                        WikiThumbnailView(
                            url: iconURL,
                            isPixelArt: true,
                            fallbackSystemImage: fallbackSystemImage,
                            fallbackTint: GlassPalette.accent,
                            size: 50,
                            cornerRadius: 14
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title).font(.title3.weight(.bold))
                            Text("键名：\(rawKey)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    TextField("输入数量 (0 ~ \(maxValue))", text: $textValue)
                        .keyboardType(.numberPad)
                        .font(.title2.monospacedDigit().weight(.semibold))
                        .padding(14)
                        .liquidGlassCard(cornerRadius: 16)

                    HStack(spacing: 10) {
                        ForEach(quickValues, id: \.self) { val in
                            quickBtn("\(val)", val)
                        }
                    }

                    Spacer()

                    Button {
                        let v = max(0, min(maxValue, Int(textValue) ?? initialValue))
                        onSave(v)
                        dismiss()
                    } label: {
                        Text("确认修改")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LiquidGlassButtonStyle(prominent: true))
                }
                .padding(20)
            }
            .navigationTitle("修改数量")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func quickBtn(_ label: String, _ val: Int) -> some View {
        Button {
            textValue = String(val)
        } label: {
            Text(label)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(LiquidGlassButtonStyle(prominent: false))
    }
}
