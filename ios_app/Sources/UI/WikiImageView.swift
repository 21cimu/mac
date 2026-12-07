import SwiftUI
import UIKit

/// 通用离线 Wiki 图片缩略图组件：
/// - 命中 NSCache 时同步直出，滚动复用零闪烁；
/// - 像素图启用 `.interpolation(.none)` 保持像素边缘锐利；
/// - 缺失图片或未执行抓取脚本时自动回退至 SF Symbols 占位图标。
public struct WikiThumbnailView: View {
    public let url: URL?
    public let isPixelArt: Bool
    public let fallbackSystemImage: String
    public let fallbackTint: Color
    public let size: CGFloat
    public let cornerRadius: CGFloat
    public let badgeSystemImage: String?
    public let dimmed: Bool

    @State private var loadedImage: UIImage?

    public init(
        url: URL?,
        isPixelArt: Bool = true,
        fallbackSystemImage: String,
        fallbackTint: Color = GlassPalette.accent,
        size: CGFloat = 44,
        cornerRadius: CGFloat = 12,
        badgeSystemImage: String? = nil,
        dimmed: Bool = false
    ) {
        self.url = url
        self.isPixelArt = isPixelArt
        self.fallbackSystemImage = fallbackSystemImage
        self.fallbackTint = fallbackTint
        self.size = size
        self.cornerRadius = cornerRadius
        self.badgeSystemImage = badgeSystemImage
        self.dimmed = dimmed
        if let url, let hit = WikiAssetStore.shared.cachedImage(for: url) {
            _loadedImage = State(initialValue: hit)
        }
    }

    private var activeImage: UIImage? {
        if let loadedImage { return loadedImage }
        if let url { return WikiAssetStore.shared.cachedImage(for: url) }
        return nil
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            shape
                .fill(fallbackTint.opacity(dimmed ? 0.08 : 0.14))
                .overlay(
                    shape.strokeBorder(fallbackTint.opacity(dimmed ? 0.14 : 0.28), lineWidth: 0.8)
                )

            if let uiImage = activeImage {
                Image(uiImage: uiImage)
                    .interpolation(isPixelArt ? .none : .high)
                    .resizable()
                    .scaledToFit()
                    .padding(isPixelArt ? max(3, size * 0.10) : 2)
                    .opacity(dimmed ? 0.55 : 1.0)
            } else {
                Image(systemName: fallbackSystemImage)
                    .font(.system(size: size * 0.42, weight: .semibold))
                    .foregroundStyle(dimmed ? Color.secondary : fallbackTint)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(alignment: .bottomTrailing) {
            if let badge = badgeSystemImage {
                Image(systemName: badge)
                    .font(.system(size: max(8, size * 0.22), weight: .bold))
                    .foregroundStyle(.white)
                    .padding(3)
                    .background(Circle().fill(fallbackTint.gradient))
                    .offset(x: 2, y: 2)
            }
        }
        .task(id: url) {
            guard let url else {
                loadedImage = nil
                return
            }
            if let hit = WikiAssetStore.shared.cachedImage(for: url) {
                loadedImage = hit
                return
            }
            loadedImage = await WikiAssetStore.shared.loadImage(for: url)
        }
    }
}

/// 角色详情页顶部的立绘/像素展示横幅，点击可打开高清全屏立绘预览。
public struct HeroPortraitBanner: View {
    public let heroKey: String
    public let heroDisplayName: String
    public let unlocked: Bool
    public let level: Int
    public let ownedSkills: Int
    public let totalSkills: Int
    public let ownedSkins: Int
    public let totalSkins: Int
    public let onTapPreview: () -> Void

    @State private var artImage: UIImage?
    @State private var spriteImage: UIImage?

    private var artURL: URL? { WikiAssetStore.shared.heroArtURL(hero: heroKey, skinIndex: 0) }
    private var spriteURL: URL? { WikiAssetStore.shared.heroSpriteURL(hero: heroKey, skinIndex: 0) }

    public var body: some View {
        Button(action: onTapPreview) {
            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(
                            RadialGradient(
                                colors: [
                                    (unlocked ? GlassPalette.accentBright : Color.gray).opacity(0.28),
                                    (unlocked ? GlassPalette.accent : Color.gray).opacity(0.06),
                                ],
                                center: .center,
                                startRadius: 6,
                                endRadius: 68
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
                        )

                    if let art = artImage {
                        Image(uiImage: art)
                            .resizable()
                            .scaledToFit()
                            .padding(6)
                    } else if let sp = spriteImage {
                        Image(uiImage: sp)
                            .interpolation(.none)
                            .resizable()
                            .scaledToFit()
                            .padding(14)
                    } else {
                        Image(systemName: unlocked ? "person.fill.checkmark" : "person.fill")
                            .font(.system(size: 36, weight: .semibold))
                            .foregroundStyle(unlocked ? GlassPalette.accent : .secondary)
                    }
                }
                .frame(width: 96, height: 108)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text(heroDisplayName)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.primary)
                        if unlocked {
                            GlassBadge("Lv.\(level)", tint: GlassPalette.accent)
                        } else {
                            GlassBadge("未解锁", tint: .secondary)
                        }
                    }

                    Text("技能 \(ownedSkills)/\(totalSkills)  ·  皮肤 \(ownedSkins)/\(totalSkins)")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    if artURL != nil || spriteURL != nil {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.up.left.and.arrow.down.right")
                                .font(.caption2.weight(.semibold))
                            Text(artURL != nil ? "点击查看高清立绘" : "点击放大查看像素图")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(GlassPalette.accent)
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .liquidGlassCard(cornerRadius: 24, tint: unlocked ? GlassPalette.accent : nil)
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(artURL == nil && spriteURL == nil)
        .task(id: heroKey) {
            if let u = artURL {
                artImage = await WikiAssetStore.shared.loadImage(for: u)
            } else {
                artImage = nil
            }
            if let u = spriteURL {
                spriteImage = await WikiAssetStore.shared.loadImage(for: u)
            } else {
                spriteImage = nil
            }
        }
    }
}

/// 皮肤/角色高清立绘全屏预览弹窗（支持「高清立绘 / 像素原图」切换以及直接在弹窗内解锁皮肤）。
public struct SkinPreviewTarget: Identifiable {
    public let heroKey: String
    public let heroDisplayName: String
    public let skinIndex: Int
    public let skinDisplayName: String
    public let skinArrayIndex: Int?
    public var id: String { "\(heroKey)_\(skinIndex)" }
}

public struct SkinPortraitPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var vm: EditorViewModel
    let heroIndex: Int
    let target: SkinPreviewTarget

    @State private var artImage: UIImage?
    @State private var spriteImage: UIImage?
    @State private var showPixelMode: Bool = false

    private var artURL: URL? { WikiAssetStore.shared.heroArtURL(hero: target.heroKey, skinIndex: target.skinIndex) }
    private var spriteURL: URL? { WikiAssetStore.shared.heroSpriteURL(hero: target.heroKey, skinIndex: target.skinIndex) }

    public var body: some View {
        let hero = vm.heroes[heroIndex]
        let isDefaultSkin = (target.skinIndex == 0)
        NavigationStack {
            ZStack {
                LiquidGlassCanvas()
                VStack(spacing: 16) {
                    if artURL != nil && spriteURL != nil {
                        Picker("视图", selection: $showPixelMode) {
                            Text("高清立绘").tag(false)
                            Text("像素原图").tag(true)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 20)
                    }

                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(
                                RadialGradient(
                                    colors: [
                                        Color.purple.opacity(0.22),
                                        GlassPalette.accent.opacity(0.08),
                                        Color.clear,
                                    ],
                                    center: .center,
                                    startRadius: 16,
                                    endRadius: 200
                                )
                            )
                            .liquidGlassCard(cornerRadius: 28, tint: .purple)

                        if !showPixelMode, let art = artImage {
                            Image(uiImage: art)
                                .resizable()
                                .scaledToFit()
                                .padding(18)
                                .shadow(color: .black.opacity(0.22), radius: 14, y: 8)
                        } else if let sp = spriteImage {
                            VStack(spacing: 12) {
                                Image(uiImage: sp)
                                    .interpolation(.none)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 200, maxHeight: 200)
                                if artURL == nil {
                                    GlassBadge("该皮肤暂仅收录像素图", tint: .secondary)
                                }
                            }
                            .padding(24)
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "photo")
                                    .font(.system(size: 42))
                                    .foregroundStyle(.secondary)
                                Text("暂未收录该皮肤图片")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.horizontal, 16)

                    // 底部皮肤信息与快捷解锁开关
                    VStack(spacing: 10) {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(target.skinDisplayName)
                                    .font(.headline)
                                Text("\(target.heroDisplayName) · 皮肤 #\(target.skinIndex)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let sArrIdx = target.skinArrayIndex,
                               vm.heroes[heroIndex].skins.indices.contains(sArrIdx) {
                                if isDefaultSkin {
                                    GlassBadge(
                                        hero.unlocked ? "默认自带" : "随角色解锁",
                                        tint: hero.unlocked ? GlassPalette.okGreen : .secondary
                                    )
                                } else {
                                    Toggle("已拥有", isOn: Binding(
                                        get: { vm.heroes[heroIndex].skins[sArrIdx].owned },
                                        set: { vm.setHeroSkin(heroIndex: heroIndex, skinArrayIndex: sArrIdx, owned: $0) }
                                    ))
                                    .labelsHidden()
                                    .tint(.purple)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .liquidGlassCard(cornerRadius: 20, tint: .purple)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
                .padding(.top, 8)
            }
            .navigationTitle(target.skinDisplayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task(id: target.id) {
                showPixelMode = (artURL == nil)
                if let u = artURL {
                    artImage = await WikiAssetStore.shared.loadImage(for: u)
                }
                if let u = spriteURL {
                    spriteImage = await WikiAssetStore.shared.loadImage(for: u)
                }
            }
        }
    }
}
