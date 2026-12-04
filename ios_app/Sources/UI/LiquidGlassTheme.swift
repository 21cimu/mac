import SwiftUI

/// Liquid Glass 液态玻璃设计系统：
/// - 在 Xcode 26 / iOS 26+ 环境自动启用原生 `.glassEffect`；
/// - 在 iOS 16~18 环境以多层 `.ultraThinMaterial` + 方向性高光玻璃描边 + 柔光折射实现一致的液态玻璃质感。
public enum GlassPalette {
    public static let accent = Color(red: 0.11, green: 0.48, blue: 0.54)       // 温润青石蓝
    public static let accentBright = Color(red: 0.22, green: 0.67, blue: 0.72) // 折射亮青
    public static let warmAmber = Color(red: 0.85, green: 0.56, blue: 0.20)    // 战令/高亮琥珀
    public static let okGreen = Color(red: 0.18, green: 0.64, blue: 0.44)
    public static let dangerRed = Color(red: 0.82, green: 0.26, blue: 0.26)
}

/// 自适应浅/深色模式的微光流体背景（让前景液态玻璃产生柔和折射层次）。
public struct LiquidGlassCanvas: View {
    @Environment(\.colorScheme) private var scheme

    public init() {}

    public var body: some View {
        ZStack {
            if scheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.09, blue: 0.13),
                        Color(red: 0.07, green: 0.12, blue: 0.16),
                        Color(red: 0.09, green: 0.10, blue: 0.15),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(GlassPalette.accentBright.opacity(0.24))
                    .frame(width: 340, height: 340)
                    .blur(radius: 90)
                    .offset(x: -120, y: -220)
                Circle()
                    .fill(Color(red: 0.28, green: 0.42, blue: 0.78).opacity(0.18))
                    .frame(width: 300, height: 300)
                    .blur(radius: 95)
                    .offset(x: 140, y: 120)
                Circle()
                    .fill(GlassPalette.warmAmber.opacity(0.12))
                    .frame(width: 240, height: 240)
                    .blur(radius: 85)
                    .offset(x: -90, y: 290)
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.93, green: 0.96, blue: 0.98),
                        Color(red: 0.96, green: 0.95, blue: 0.93),
                        Color(red: 0.91, green: 0.95, blue: 0.97),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Circle()
                    .fill(GlassPalette.accentBright.opacity(0.22))
                    .frame(width: 340, height: 340)
                    .blur(radius: 85)
                    .offset(x: -130, y: -230)
                Circle()
                    .fill(Color(red: 0.52, green: 0.72, blue: 0.95).opacity(0.22))
                    .frame(width: 300, height: 300)
                    .blur(radius: 90)
                    .offset(x: 150, y: 110)
                Circle()
                    .fill(GlassPalette.warmAmber.opacity(0.16))
                    .frame(width: 260, height: 260)
                    .blur(radius: 85)
                    .offset(x: -100, y: 300)
            }
        }
        .ignoresSafeArea()
    }
}

public struct LiquidGlassCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let cornerRadius: CGFloat
    let tint: Color?

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(
                    tint.map { .regular.tint($0.opacity(0.16)) } ?? .regular,
                    in: shape
                )
        } else {
            fallbackGlass(content: content, shape: shape)
        }
        #else
        fallbackGlass(content: content, shape: shape)
        #endif
    }

    @ViewBuilder
    private func fallbackGlass(content: Content, shape: RoundedRectangle) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint.opacity(scheme == .dark ? 0.14 : 0.08))
                    }
                    // 顶部液态高光折射层
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(scheme == .dark ? 0.13 : 0.45),
                                Color.white.opacity(0.01),
                                Color.clear,
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay {
                // 方向性镜面玻璃边缘描边
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.36 : 0.85),
                            Color.white.opacity(scheme == .dark ? 0.08 : 0.22),
                            Color.white.opacity(scheme == .dark ? 0.22 : 0.55),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
            }
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0.34 : 0.08),
                radius: 16,
                x: 0,
                y: 8
            )
    }
}

public struct LiquidGlassButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    let prominent: Bool
    let tint: Color

    public init(prominent: Bool = false, tint: Color = GlassPalette.accent) {
        self.prominent = prominent
        self.tint = tint
    }

    public func makeBody(configuration: Configuration) -> some View {
        let shape = Capsule()
        let base = configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

        return Group {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                if prominent {
                    base
                        .background(shape.fill(tint.gradient))
                        .glassEffect(.regular.interactive(), in: shape)
                } else {
                    base
                        .glassEffect(.regular.interactive(), in: shape)
                }
            } else {
                fallbackButton(base: base, shape: shape)
            }
            #else
            fallbackButton(base: base, shape: shape)
            #endif
        }
        .contentShape(shape)
        .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.72), value: configuration.isPressed)
    }

    @ViewBuilder
    private func fallbackButton(base: some View, shape: Capsule) -> some View {
        base
            .background {
                if prominent {
                    shape.fill(
                        LinearGradient(
                            colors: [tint.opacity(0.95), GlassPalette.accentBright.opacity(0.9)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                } else {
                    shape.fill(.thinMaterial)
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(prominent ? 0.55 : (scheme == .dark ? 0.35 : 0.85)),
                            Color.white.opacity(prominent ? 0.15 : 0.12),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .shadow(
                color: (prominent ? tint : Color.black).opacity(prominent ? 0.32 : 0.08),
                radius: prominent ? 12 : 8,
                x: 0,
                y: 4
            )
    }
}

public extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 22, tint: Color? = nil) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }
}

public struct GlassMetricPill: View {
    let title: String
    let value: String
    let icon: String
    var tint: Color = GlassPalette.accent

    public init(title: String, value: String, icon: String, tint: Color = GlassPalette.accent) {
        self.title = title
        self.value = value
        self.icon = icon
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .liquidGlassCard(cornerRadius: 18, tint: tint)
    }
}

public struct GlassBadge: View {
    let text: String
    let tint: Color

    public init(_ text: String, tint: Color = GlassPalette.accent) {
        self.text = text
        self.tint = tint
    }

    public var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(0.14)))
            .overlay(Capsule().strokeBorder(tint.opacity(0.32), lineWidth: 0.7))
    }
}
