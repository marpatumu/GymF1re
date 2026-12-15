import SwiftUI
import UIKit

enum EmberTheme {
    static let ember = Color(red: 1.0, green: 90/255, blue: 31/255)
    static let emberGlow = Color(red: 1.0, green: 146/255, blue: 64/255)
    static let emberDeep = Color(red: 214/255, green: 42/255, blue: 12/255)

    static let emberGradient = LinearGradient(
        colors: [emberGlow, ember, emberDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func canvas(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 8/255, green: 9/255, blue: 13/255) : Color(red: 245/255, green: 245/255, blue: 248/255)
    }

    static func card(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 19/255, green: 21/255, blue: 28/255) : Color.white
    }

    static func elevated(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 29/255, green: 32/255, blue: 42/255) : Color(red: 237/255, green: 238/255, blue: 243/255)
    }

    static func hairline(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)
    }

    static func rimGradient(_ scheme: ColorScheme) -> LinearGradient {
        LinearGradient(
            colors: scheme == .dark
                ? [Color.white.opacity(0.18), Color.white.opacity(0.03)]
                : [Color.white.opacity(0.95), Color.black.opacity(0.07)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static func accentInk(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? emberGlow : Color(red: 204/255, green: 56/255, blue: 8/255)
    }

    static func muscleColor(_ muscle: MuscleGroup, scheme: ColorScheme) -> Color {
        switch muscle {
        case .chest:
            return scheme == .dark ? emberGlow : ember
        case .back:
            return scheme == .dark ? Color(red: 56/255, green: 189/255, blue: 248/255) : Color(red: 2/255, green: 132/255, blue: 199/255)
        case .shoulders:
            return scheme == .dark ? Color(red: 167/255, green: 139/255, blue: 250/255) : Color(red: 109/255, green: 40/255, blue: 217/255)
        case .triceps, .biceps:
            return scheme == .dark ? Color(red: 251/255, green: 191/255, blue: 36/255) : Color(red: 194/255, green: 98/255, blue: 6/255)
        case .abs:
            return scheme == .dark ? Color(red: 52/255, green: 211/255, blue: 153/255) : Color(red: 5/255, green: 150/255, blue: 105/255)
        case .warmup:
            return scheme == .dark ? Color(red: 45/255, green: 212/255, blue: 191/255) : Color(red: 13/255, green: 148/255, blue: 136/255)
        }
    }

    static func muscleColor(id: String, scheme: ColorScheme) -> Color {
        switch id {
        case "胸": muscleColor(.chest, scheme: scheme)
        case "背": muscleColor(.back, scheme: scheme)
        case "肩", "肩中束", "肩后束", "肩前束": muscleColor(.shoulders, scheme: scheme)
        case "三头", "二头": muscleColor(.triceps, scheme: scheme)
        case "腹": muscleColor(.abs, scheme: scheme)
        case "热身": muscleColor(.warmup, scheme: scheme)
        default: accentInk(scheme)
        }
    }
}

/// Subtle atmospheric MeshGradient behind content so iOS 26 Liquid Glass tabs,
/// bottom accessories, and floating buttons genuinely refract living ambient light.
struct AtmosphericBackdrop: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colors: [Color] = scheme == .dark
            ? [
                Color(red: 28/255, green: 15/255, blue: 13/255),
                Color(red: 12/255, green: 13/255, blue: 20/255),
                Color(red: 16/255, green: 18/255, blue: 29/255),
                Color(red: 11/255, green: 11/255, blue: 16/255),
                Color(red: 17/255, green: 13/255, blue: 18/255),
                Color(red: 9/255, green: 12/255, blue: 20/255),
                Color(red: 7/255, green: 8/255, blue: 12/255),
                Color(red: 14/255, green: 10/255, blue: 13/255),
                Color(red: 8/255, green: 9/255, blue: 14/255),
            ]
            : [
                Color(red: 255/255, green: 243/255, blue: 236/255),
                Color(red: 246/255, green: 246/255, blue: 250/255),
                Color(red: 239/255, green: 244/255, blue: 252/255),
                Color(red: 248/255, green: 246/255, blue: 245/255),
                Color(red: 245/255, green: 245/255, blue: 248/255),
                Color(red: 242/255, green: 244/255, blue: 249/255),
                Color(red: 244/255, green: 244/255, blue: 247/255),
                Color(red: 248/255, green: 244/255, blue: 241/255),
                Color(red: 243/255, green: 244/255, blue: 248/255),
            ]

        MeshGradient(
            width: 3,
            height: 3,
            points: [
                [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                [0.0, 0.5], [0.5, 0.45], [1.0, 0.5],
                [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
            ],
            colors: colors
        )
        .ignoresSafeArea()
    }
}

// MARK: - Native iOS 26 Liquid Glass Modifiers (with graceful iOS 18 fallback)

struct LiquidGlassCluster<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 12, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

extension View {
    @ViewBuilder
    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: .capsule)
                } else {
                    self.glassEffect(.regular.tint(tint), in: .capsule)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: .capsule)
                } else {
                    self.glassEffect(.regular, in: .capsule)
                }
            }
        } else {
            self
                .background {
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().fill((tint ?? Color.clear).opacity(0.18)))
                }
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8).allowsHitTesting(false))
        }
    }

    @ViewBuilder
    func liquidGlassRounded(_ radius: CGFloat = 22, tint: Color? = nil, interactive: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: shape)
                } else {
                    self.glassEffect(.regular.tint(tint), in: shape)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: shape)
                } else {
                    self.glassEffect(.regular, in: shape)
                }
            }
        } else {
            self
                .background {
                    shape
                        .fill(.ultraThinMaterial)
                        .overlay(shape.fill((tint ?? Color.clear).opacity(0.14)))
                }
                .overlay(shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8).allowsHitTesting(false))
        }
    }

    @ViewBuilder
    func liquidGlassCircle(tint: Color? = nil, interactive: Bool = true) -> some View {
        if #available(iOS 26.0, *) {
            if let tint {
                if interactive {
                    self.glassEffect(.regular.tint(tint).interactive(), in: .circle)
                } else {
                    self.glassEffect(.regular.tint(tint), in: .circle)
                }
            } else {
                if interactive {
                    self.glassEffect(.regular.interactive(), in: .circle)
                } else {
                    self.glassEffect(.regular, in: .circle)
                }
            }
        } else {
            self
                .background {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .overlay(Circle().fill((tint ?? Color.clear).opacity(0.16)))
                }
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8).allowsHitTesting(false))
        }
    }

    @ViewBuilder
    func gymGlassButton(prominent: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }
}

// MARK: - Content Layer Surfaces (Clean High-Contrast Cards per Apple iOS 26 HIG)

struct SurfaceCardModifier: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 16
    var radius: CGFloat = 24

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EmberTheme.card(scheme).opacity(scheme == .dark ? 0.86 : 0.94), in: shape)
            .overlay(shape.strokeBorder(EmberTheme.rimGradient(scheme), lineWidth: 0.75).allowsHitTesting(false))
            .shadow(color: Color.black.opacity(scheme == .dark ? 0.30 : 0.055), radius: scheme == .dark ? 14 : 12, y: 5)
    }
}

extension View {
    func surfaceCard(padding: CGFloat = 16, radius: CGFloat = 24) -> some View {
        modifier(SurfaceCardModifier(padding: padding, radius: radius))
    }
}

struct EmberProgressRing: View {
    let progress: Double
    let size: CGFloat
    let lineWidth: CGFloat
    var trackColor: Color = Color.white.opacity(0.14)
    var accent: Color = EmberTheme.ember
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let clamped = min(1, max(0, progress))
        ZStack {
            Circle().stroke(trackColor, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: clamped)
                .stroke(
                    LinearGradient(colors: [EmberTheme.emberGlow, accent], startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.8), value: clamped)
        }
        .frame(width: size, height: size)
    }
}

struct EmberBadge: View {
    let text: String
    var icon: String? = nil
    var foreground: Color = EmberTheme.emberGlow
    var background: Color = EmberTheme.ember.opacity(0.18)

    var body: some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.caption2.weight(.bold)) }
            Text(text)
                .font(.caption2.weight(.bold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(foreground)
        .background(background, in: Capsule())
        .fixedSize(horizontal: true, vertical: false)
    }
}

@MainActor
enum PosterImageCache {
    private static let cache = NSCache<NSURL, UIImage>()

    static func image(for url: URL?) -> UIImage? {
        guard let url else { return nil }
        let key = url as NSURL
        if let hit = cache.object(forKey: key) { return hit }
        guard let loaded = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(loaded, forKey: key)
        return loaded
    }
}

struct OfflinePosterView: View {
    let exerciseID: String
    let mediaStore: MediaStore
    var width: CGFloat = 62
    var height: CGFloat = 46
    var cornerRadius: CGFloat = 12
    var showPlayBadge: Bool = true
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let url = mediaStore.posterURL(for: exerciseID)
        let def = mediaStore.exercise(exerciseID)
        let accent = def.map { EmberTheme.muscleColor($0.muscle, scheme: scheme) } ?? EmberTheme.ember
        ZStack {
            if let img = PosterImageCache.image(for: url) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipped()
                Color.black.opacity(showPlayBadge ? 0.06 : 0.12)
            } else {
                LinearGradient(
                    colors: [
                        accent.opacity(scheme == .dark ? 0.24 : 0.16),
                        EmberTheme.elevated(scheme)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                if !showPlayBadge {
                    Image(systemName: def?.isWarmup == true ? "figure.flexibility" : "figure.strengthtraining.traditional")
                        .font(.system(size: min(width, height) * 0.28, weight: .semibold))
                        .foregroundStyle(accent.opacity(0.65))
                }
            }
            if showPlayBadge {
                Image(systemName: "play.fill")
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(Color.white)
                    .frame(width: 17, height: 17)
                    .background(EmberTheme.ember.opacity(0.92), in: Circle())
                    .shadow(color: Color.black.opacity(0.45), radius: 3, y: 1)
                    .padding(4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
            }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.75)
                .allowsHitTesting(false)
        )
        .onAppear {
            mediaStore.ensurePosterLoaded(for: exerciseID)
        }
        .onChange(of: exerciseID) { _, newID in
            mediaStore.ensurePosterLoaded(for: newID)
        }
        .onChange(of: mediaStore.isNetworkConnected) { _, connected in
            if connected { mediaStore.ensurePosterLoaded(for: exerciseID) }
        }
        .onChange(of: mediaStore.isOnCellular) { _, _ in
            mediaStore.ensurePosterLoaded(for: exerciseID)
        }
    }
}
