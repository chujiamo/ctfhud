import AppKit
import SwiftUI

// MARK: - Sakura Liquid Glass Palette & Appearances

enum SakuraAppearance: String, Equatable {
    case midnight
    case pearl

    var isDark: Bool { self == .midnight }
}

struct SakuraPalette: Equatable {
    // Reference foundation colors:
    // Sakura Pink:    #F5B8D0
    // Rose Gold:      #D9A0B5
    // Pearl White:    #FFF0F7
    // Muted Lavender: #A88AAE
    // Deep Plum:      #2D1D30
    // Midnight:       #160F19

    static let refSakuraPink    = Color(red: 245.0 / 255.0, green: 184.0 / 255.0, blue: 208.0 / 255.0) // #F5B8D0
    static let refRoseGold      = Color(red: 217.0 / 255.0, green: 160.0 / 255.0, blue: 181.0 / 255.0) // #D9A0B5
    static let refPearlWhite    = Color(red: 255.0 / 255.0, green: 240.0 / 255.0, blue: 247.0 / 255.0) // #FFF0F7
    static let refMutedLavender = Color(red: 168.0 / 255.0, green: 138.0 / 255.0, blue: 174.0 / 255.0) // #A88AAE
    static let refDeepPlum      = Color(red:  45.0 / 255.0, green:  29.0 / 255.0, blue:  48.0 / 255.0) // #2D1D30
    static let refMidnight      = Color(red:  22.0 / 255.0, green:  15.0 / 255.0, blue:  25.0 / 255.0) // #160F19

    let appearance: SakuraAppearance
    let highContrast: Bool

    // Tier 0 — Window Canvas
    let canvasBase: Color
    let canvasElevated: Color
    let canvasAmbientTopLeft: Color
    let canvasAmbientBottomRight: Color

    // Tier 1 — Primary HUD Vessel
    let vesselTintTop: Color
    let vesselTintMid: Color
    let vesselTintBottom: Color
    let vesselOpaqueFallback: Color

    // Tier 2 — Content Containers & Telemetry Wells
    let containerFill: Color
    let containerOpaqueFill: Color
    let containerBorder: Color
    let metricWellFill: Color
    let metricWellBorder: Color

    // Tier 3 — Interactive Controls & Floating Bars
    let floatingBarFill: Color
    let controlFill: Color
    let controlHoverFill: Color
    let controlPressedFill: Color
    let controlSelectedFill: Color
    let controlBorder: Color
    let prominentButtonTop: Color
    let prominentButtonBottom: Color
    let prominentButtonInk: Color

    // Tier 4 — Modal & Popover Surfaces
    let modalFill: Color

    // User Team Translucent Sakura Highlight Material
    let userTeamTint: Color
    let userTeamBase: Color
    let userTeamBorder: Color

    // Typography Ink Tokens (WCAG AA/AAA verified)
    let textPrimary: Color
    let textSecondary: Color
    let textTertiary: Color
    let sakuraHighlight: Color     // Primary numeric/metric highlight ink
    let champagneRose: Color       // Refined light accent / label ink
    let roseGoldAccent: Color      // Accent borders, dividers, icons
    let roseGoldInk: Color         // Legible text-safe rose-gold ink

    // Optical Glass Physics (Specular Rim, Inner Refraction, Shadow)
    let specularBright: Color
    let specularMid: Color
    let specularShadow: Color
    let innerRefractionTop: Color
    let innerRefractionBottom: Color
    let internalSheenTop: Color
    let pointerGlow: Color
    let dividerTint: Color
    let shadowColor: Color
    let fieldFill: Color
    let fieldBorder: Color

    // Semantic Status Colors (Non-monolithic; never all pink)
    let statusSuccess: Color
    let statusWarning: Color
    let statusError: Color
    let statusInfo: Color

    // Chart Data Series Tokens
    let chartPrimaryLine: Color
    let chartPrimaryAreaTop: Color
    let chartPrimaryAreaBottom: Color
    let chartRivalOne: Color
    let chartRivalTwo: Color
    let chartRivalThree: Color
    let chartGridLine: Color

    var isDark: Bool { appearance == .midnight }

    static func resolve(mode: HUDThemeMode, systemScheme: ColorScheme, highContrast: Bool = false) -> SakuraPalette {
        let resolved: SakuraAppearance
        switch mode {
        case .midnightSakura:
            resolved = .midnight
        case .pearlSakura:
            resolved = .pearl
        case .system:
            resolved = (systemScheme == .light) ? .pearl : .midnight
        }
        return resolved == .midnight ? midnight(highContrast: highContrast) : pearl(highContrast: highContrast)
    }

    static func midnight(highContrast: Bool = false) -> SakuraPalette {
        SakuraPalette(
            appearance: .midnight,
            highContrast: highContrast,
            canvasBase: Color(red: 0.086, green: 0.059, blue: 0.098),               // #160F19 Midnight
            canvasElevated: Color(red: 0.118, green: 0.078, blue: 0.133),           // #1E1422
            canvasAmbientTopLeft: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.085),
            canvasAmbientBottomRight: Color(red: 0.659, green: 0.541, blue: 0.682).opacity(0.055),
            vesselTintTop: Color(red: 0.145, green: 0.094, blue: 0.165),            // #25182A
            vesselTintMid: Color(red: 0.114, green: 0.075, blue: 0.129),            // #1D1321
            vesselTintBottom: Color(red: 0.086, green: 0.059, blue: 0.098),         // #160F19
            vesselOpaqueFallback: Color(red: 0.106, green: 0.071, blue: 0.122),     // #1B121F
            containerFill: Color(red: 0.157, green: 0.102, blue: 0.176).opacity(highContrast ? 0.94 : 0.82),
            containerOpaqueFill: Color(red: 0.153, green: 0.098, blue: 0.173),      // #27192C
            containerBorder: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(highContrast ? 0.42 : 0.20),
            metricWellFill: Color(red: 0.176, green: 0.114, blue: 0.188).opacity(highContrast ? 0.84 : 0.58), // #2D1D30
            metricWellBorder: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(highContrast ? 0.38 : 0.19),
            floatingBarFill: Color(red: 0.176, green: 0.114, blue: 0.196).opacity(0.76),
            controlFill: Color(red: 0.212, green: 0.137, blue: 0.231).opacity(0.68),
            controlHoverFill: Color(red: 0.263, green: 0.173, blue: 0.286).opacity(0.84),
            controlPressedFill: Color(red: 0.165, green: 0.106, blue: 0.184).opacity(0.90),
            controlSelectedFill: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.20),
            controlBorder: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(highContrast ? 0.46 : 0.26),
            prominentButtonTop: Color(red: 0.945, green: 0.706, blue: 0.796),       // Soft Sakura #F1B4CB
            prominentButtonBottom: Color(red: 0.835, green: 0.584, blue: 0.682),    // Brushed Rose Gold #D595AE
            prominentButtonInk: Color(red: 0.122, green: 0.075, blue: 0.133),       // Deep Obsidian Plum #1F1322
            modalFill: Color(red: 0.137, green: 0.090, blue: 0.157).opacity(0.94),
            userTeamTint: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.16),
            userTeamBase: Color(red: 0.196, green: 0.125, blue: 0.212).opacity(0.66),
            userTeamBorder: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.50),
            textPrimary: Color(red: 1.000, green: 0.941, blue: 0.969),              // #FFF0F7 Pearl White (16.3:1)
            textSecondary: highContrast
                ? Color(red: 0.855, green: 0.773, blue: 0.875)                      // #DAC5DF
                : Color(red: 0.769, green: 0.659, blue: 0.792),                     // #C4A8CA (8.4:1)
            textTertiary: highContrast
                ? Color(red: 0.769, green: 0.659, blue: 0.792)
                : Color(red: 0.659, green: 0.541, blue: 0.682),                     // #A88AAE (5.9:1)
            sakuraHighlight: Color(red: 0.961, green: 0.722, blue: 0.816),          // #F5B8D0 (10.8:1)
            champagneRose: Color(red: 0.984, green: 0.878, blue: 0.925),            // #FBE0EC (13.8:1)
            roseGoldAccent: Color(red: 0.851, green: 0.627, blue: 0.710),           // #D9A0B5
            roseGoldInk: Color(red: 0.878, green: 0.667, blue: 0.749),              // #E0AABF (9.1:1)
            specularBright: Color(red: 1.000, green: 0.929, blue: 0.961).opacity(highContrast ? 0.75 : 0.54),
            specularMid: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(highContrast ? 0.50 : 0.30),
            specularShadow: Color(red: 0.431, green: 0.294, blue: 0.400).opacity(0.24),
            innerRefractionTop: Color(red: 1.000, green: 0.941, blue: 0.969).opacity(0.14),
            innerRefractionBottom: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.08),
            internalSheenTop: Color(red: 1.000, green: 0.933, blue: 0.965).opacity(0.075),
            pointerGlow: Color(red: 0.984, green: 0.878, blue: 0.925).opacity(0.11),
            dividerTint: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.24),
            shadowColor: Color(red: 0.035, green: 0.016, blue: 0.043).opacity(0.54),
            fieldFill: Color(red: 0.098, green: 0.063, blue: 0.114).opacity(0.74),
            fieldBorder: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.24),
            statusSuccess: Color(red: 0.471, green: 0.851, blue: 0.651),            // #78D9A6 Celadon Jade (10.5:1)
            statusWarning: Color(red: 0.941, green: 0.765, blue: 0.490),            // #F0C37D Kintsugi Amber (11.0:1)
            statusError: Color(red: 0.949, green: 0.522, blue: 0.494),              // #F2857E Vermilion Beni (7.2:1)
            statusInfo: Color(red: 0.541, green: 0.780, blue: 0.929),               // #8AC7ED Sora Mist (9.8:1)
            chartPrimaryLine: Color(red: 0.961, green: 0.722, blue: 0.816),         // #F5B8D0
            chartPrimaryAreaTop: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.26),
            chartPrimaryAreaBottom: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.01),
            chartRivalOne: Color(red: 0.686, green: 0.580, blue: 0.718),            // Restrained Lavender
            chartRivalTwo: Color(red: 0.529, green: 0.612, blue: 0.729),            // Cool Slate Mauve
            chartRivalThree: Color(red: 0.761, green: 0.686, blue: 0.635),          // Champagne Taupe
            chartGridLine: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.15)
        )
    }

    static func pearl(highContrast: Bool = false) -> SakuraPalette {
        SakuraPalette(
            appearance: .pearl,
            highContrast: highContrast,
            canvasBase: Color(red: 0.992, green: 0.945, blue: 0.969),               // #FDF1F7 Pearl Blush
            canvasElevated: Color(red: 1.000, green: 0.969, blue: 0.984),           // #FFF7FB
            canvasAmbientTopLeft: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.22),
            canvasAmbientBottomRight: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.12),
            vesselTintTop: Color(red: 1.000, green: 0.973, blue: 0.988),            // #FFF8FC
            vesselTintMid: Color(red: 0.996, green: 0.941, blue: 0.969),            // #FEF0F7
            vesselTintBottom: Color(red: 0.984, green: 0.902, blue: 0.941),         // #FBE6F0
            vesselOpaqueFallback: Color(red: 0.996, green: 0.949, blue: 0.973),     // #FEF2F8
            containerFill: Color.white.opacity(highContrast ? 0.96 : 0.80),
            containerOpaqueFill: Color(red: 1.000, green: 0.984, blue: 0.992),      // #FFFBFD
            containerBorder: Color(red: 0.800, green: 0.569, blue: 0.663).opacity(highContrast ? 0.52 : 0.28),
            metricWellFill: Color(red: 0.988, green: 0.910, blue: 0.945).opacity(highContrast ? 0.92 : 0.74), // #FCE8F1
            metricWellBorder: Color(red: 0.812, green: 0.584, blue: 0.678).opacity(highContrast ? 0.48 : 0.28),
            floatingBarFill: Color.white.opacity(0.76),
            controlFill: Color.white.opacity(0.84),
            controlHoverFill: Color(red: 1.000, green: 0.961, blue: 0.980).opacity(0.98),
            controlPressedFill: Color(red: 0.980, green: 0.898, blue: 0.937).opacity(0.96),
            controlSelectedFill: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.32),
            controlBorder: Color(red: 0.812, green: 0.584, blue: 0.678).opacity(highContrast ? 0.56 : 0.34),
            prominentButtonTop: Color(red: 0.576, green: 0.294, blue: 0.412),       // Deep Antique Rose #934B69
            prominentButtonBottom: Color(red: 0.478, green: 0.231, blue: 0.337),    // Burnished Plum Rose #7A3B56
            prominentButtonInk: Color(red: 1.000, green: 0.961, blue: 0.980),       // Pearl White #FFF5FA
            modalFill: Color(red: 1.000, green: 0.969, blue: 0.984).opacity(0.96),
            userTeamTint: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.28),
            userTeamBase: Color.white.opacity(0.68),
            userTeamBorder: Color(red: 0.769, green: 0.478, blue: 0.596).opacity(0.56),
            textPrimary: Color(red: 0.176, green: 0.114, blue: 0.188),              // #2D1D30 Deep Plum (14.3:1)
            textSecondary: highContrast
                ? Color(red: 0.263, green: 0.169, blue: 0.278)                      // #432B47
                : Color(red: 0.357, green: 0.243, blue: 0.376),                     // #5B3E60 (8.3:1)
            textTertiary: highContrast
                ? Color(red: 0.325, green: 0.220, blue: 0.345)                      // #533858
                : Color(red: 0.435, green: 0.314, blue: 0.459),                     // #6F5075 (6.2:1)
            sakuraHighlight: Color(red: 0.490, green: 0.231, blue: 0.337),          // #7D3B56 Antique Rose (7.2:1)
            champagneRose: Color(red: 0.561, green: 0.278, blue: 0.392),            // #8F4764 Rose Gold Ink (5.9:1)
            roseGoldAccent: Color(red: 0.824, green: 0.576, blue: 0.675),           // #D293AC Metallic Rose Gold
            roseGoldInk: Color(red: 0.561, green: 0.278, blue: 0.392),              // #8F4764 (5.9:1)
            specularBright: Color.white.opacity(0.94),
            specularMid: Color(red: 0.835, green: 0.600, blue: 0.694).opacity(highContrast ? 0.74 : 0.54),
            specularShadow: Color(red: 0.729, green: 0.525, blue: 0.612).opacity(0.32),
            innerRefractionTop: Color.white.opacity(0.84),
            innerRefractionBottom: Color(red: 0.851, green: 0.627, blue: 0.710).opacity(0.24),
            internalSheenTop: Color.white.opacity(0.54),
            pointerGlow: Color.white.opacity(0.46),
            dividerTint: Color(red: 0.784, green: 0.553, blue: 0.647).opacity(0.28),
            shadowColor: Color(red: 0.369, green: 0.204, blue: 0.294).opacity(0.14),// Physically plausible plum shadow
            fieldFill: Color(red: 1.000, green: 0.980, blue: 0.990).opacity(0.94),
            fieldBorder: Color(red: 0.784, green: 0.553, blue: 0.647).opacity(0.34),
            statusSuccess: Color(red: 0.106, green: 0.431, blue: 0.286),            // #1B6E49 Matcha Jade (5.7:1)
            statusWarning: Color(red: 0.541, green: 0.314, blue: 0.051),            // #8A500D Kintsugi Amber (5.9:1)
            statusError: Color(red: 0.659, green: 0.165, blue: 0.141),              // #A82A24 Beni Crimson (6.3:1)
            statusInfo: Color(red: 0.137, green: 0.357, blue: 0.522),               // #235B85 Indigo Sora (6.6:1)
            chartPrimaryLine: Color(red: 0.678, green: 0.322, blue: 0.467),         // Deep Sakura Rose #AD5277
            chartPrimaryAreaTop: Color(red: 0.945, green: 0.659, blue: 0.776).opacity(0.38),
            chartPrimaryAreaBottom: Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.02),
            chartRivalOne: Color(red: 0.533, green: 0.427, blue: 0.569),            // Muted Plum Lavender
            chartRivalTwo: Color(red: 0.357, green: 0.451, blue: 0.569),            // Cool Slate
            chartRivalThree: Color(red: 0.576, green: 0.486, blue: 0.424),          // Warm Bronze Taupe
            chartGridLine: Color(red: 0.690, green: 0.478, blue: 0.569).opacity(0.18)
        )
    }

    func ambientGlowColor(for state: CompetitionAmbientState) -> Color {
        switch state {
        case .preContest:
            return isDark
                ? Color(red: 0.659, green: 0.541, blue: 0.682).opacity(0.13)
                : Color(red: 0.710, green: 0.600, blue: 0.745).opacity(0.18)
        case .activePhase:
            return isDark
                ? Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.13)
                : Color(red: 0.961, green: 0.722, blue: 0.816).opacity(0.24)
        case .finalPhase:
            return isDark
                ? Color(red: 0.922, green: 0.694, blue: 0.620).opacity(0.15)
                : Color(red: 0.910, green: 0.678, blue: 0.600).opacity(0.22)
        case .ended:
            return isDark
                ? Color(red: 0.560, green: 0.460, blue: 0.588).opacity(0.09)
                : Color(red: 0.745, green: 0.663, blue: 0.761).opacity(0.14)
        }
    }
}

// MARK: - Material Hierarchy & Native Backdrop Diffusion

enum SakuraMaterialTier {
    case canvas
    case vessel
    case container
    case control
    case modal
}

struct SakuraBackdropView: NSViewRepresentable {
    let material: NSVisualEffectView.Material
    let blendingMode: NSVisualEffectView.BlendingMode
    let appearance: SakuraAppearance
    let opacity: Double

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.state = .active
        view.isEmphasized = true
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: NSVisualEffectView) {
        view.material = material
        view.blendingMode = blendingMode
        view.appearance = NSAppearance(named: appearance.isDark ? .darkAqua : .aqua)
        view.alphaValue = CGFloat(min(1.0, max(0.0, opacity)))
    }
}

// Layered Sakura Liquid Glass modifier for floating functional bars & controls
// (Tier 3 functional layer). Renders crisply across macOS 13 through macOS 27
// without obscuring child text or interactive controls.
struct SakuraNativeFloatingGlassModifier: ViewModifier {
    let cornerRadius: CGFloat
    let palette: SakuraPalette
    let tintStrength: Double
    let interactive: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: max(2, cornerRadius - 1), style: .continuous)
        if reduceTransparency {
            content
                .background(shape.fill(palette.containerOpaqueFill))
                .overlay(shape.strokeBorder(palette.containerBorder, lineWidth: 1.1))
        } else {
            content
                .background {
                    ZStack {
                        shape.fill(palette.isDark ? Material.ultraThinMaterial : Material.thinMaterial)
                        shape.fill(palette.floatingBarFill)
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: palette.internalSheenTop.opacity(palette.isDark ? 1.15 : 0.92), location: 0.0),
                                    .init(color: SakuraPalette.refSakuraPink.opacity(tintStrength * (palette.isDark ? 0.55 : 0.75)), location: 0.35),
                                    .init(color: .clear, location: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    }
                    .clipShape(shape)
                }
                .overlay {
                    ZStack {
                        innerShape
                            .strokeBorder(
                                LinearGradient(
                                    colors: [palette.innerRefractionTop, .clear, palette.innerRefractionBottom],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.75
                            )
                            .padding(1)
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    colors: [palette.specularBright.opacity(0.85), palette.specularMid, palette.specularShadow],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.0
                            )
                    }
                    .allowsHitTesting(false)
                }
                .shadow(
                    color: palette.shadowColor.opacity(palette.isDark ? 0.50 : 0.75),
                    radius: palette.isDark ? 12 : 10,
                    x: 0,
                    y: 4
                )
        }
    }
}

// Bespoke Sakura Liquid Glass segmented control (replaces generic grey macOS segmented pills)
struct SakuraSegmentedControl<Option: Hashable>: View {
    let options: [(value: Option, label: String, icon: String?)]
    @Binding var selection: Option
    let palette: SakuraPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var thumbNS

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let isSelected = selection == option.value
                Button {
                    withAnimation(reduceMotion ? .none : .spring(response: 0.32, dampingFraction: 0.84)) {
                        selection = option.value
                    }
                } label: {
                    HStack(spacing: 5) {
                        if let icon = option.icon {
                            Image(systemName: icon)
                                .font(.system(size: 11, weight: isSelected ? .medium : .light))
                        }
                        Text(option.label)
                            .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                    }
                    .foregroundStyle(isSelected ? palette.sakuraHighlight : palette.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6.5)
                    .padding(.horizontal, 10)
                    .background {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                .fill(palette.controlSelectedFill)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                        .fill(
                                            LinearGradient(
                                                colors: [palette.internalSheenTop.opacity(0.9), .clear],
                                                startPoint: .top,
                                                endPoint: .bottom
                                            )
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                        .strokeBorder(palette.userTeamBorder, lineWidth: 0.9)
                                )
                                .matchedGeometryEffect(id: "SakuraSegThumb", in: thumbNS)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3.5)
        .background(
            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                .fill(palette.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                .strokeBorder(palette.containerBorder, lineWidth: 0.85)
        )
    }
}

// Primary HUD & Top Bar Optical Vessel (Tier 1)
struct SakuraLiquidGlassVessel<Content: View>: View {
    let palette: SakuraPalette
    let cornerRadius: CGFloat
    let bgOpacity: Double
    let showBorder: Bool
    let ambientState: CompetitionAmbientState
    let interactivePointer: Bool
    let solveSweepToken: Int
    let overtakeToken: Int
    var staticSolveSweepProgress: CGFloat? = nil
    var forceOvertakeGlow: Bool = false
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pointerLocation: CGPoint? = nil

    private var effectiveReduceTransparency: Bool {
        reduceTransparency || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let innerShape = RoundedRectangle(cornerRadius: max(2, cornerRadius - 1), style: .continuous)

        content()
            .background {
                ZStack {
                    if !effectiveReduceTransparency && bgOpacity > 0.02 {
                        SakuraBackdropView(
                            material: palette.isDark ? .hudWindow : .sheet,
                            blendingMode: .behindWindow,
                            appearance: palette.appearance,
                            opacity: min(1.0, bgOpacity * 1.04)
                        )
                    }

                    // Layered translucent sakura/plum body
                    shape.fill(
                        LinearGradient(
                            colors: effectiveReduceTransparency
                                ? [palette.vesselOpaqueFallback, palette.vesselOpaqueFallback]
                                : [palette.vesselTintTop, palette.vesselTintMid, palette.vesselTintBottom],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .opacity((effectiveReduceTransparency ? 0.97 : (palette.isDark ? 0.84 : 0.86)) * bgOpacity)

                    // Delicate competition-state ambient lighting (only shifts on stage transitions)
                    if bgOpacity > 0.04 {
                        GeometryReader { geo in
                            RadialGradient(
                                colors: [
                                    palette.ambientGlowColor(for: ambientState),
                                    .clear
                                ],
                                center: UnitPoint(x: 0.14, y: 0.04),
                                startRadius: 6,
                                endRadius: max(geo.size.width * 0.72, 180)
                            )
                            .opacity(bgOpacity)
                            .animation(reduceMotion ? .none : .easeInOut(duration: 1.15), value: ambientState)
                        }
                        .allowsHitTesting(false)
                    }

                    // Soft internal reflection across top bezel + subtle quartz caustic
                    if !effectiveReduceTransparency && bgOpacity > 0.04 {
                        shape.fill(
                            LinearGradient(
                                stops: [
                                    .init(color: palette.internalSheenTop.opacity(palette.isDark ? 1.25 : 0.95), location: 0.0),
                                    .init(color: palette.internalSheenTop.opacity(0.32), location: 0.20),
                                    .init(color: .clear, location: 0.44),
                                    .init(color: palette.roseGoldAccent.opacity(palette.isDark ? 0.045 : 0.075), location: 1.0)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .opacity(bgOpacity)
                        .allowsHitTesting(false)
                    }

                    // Pointer-reactive specular reflection (0% idle cost)
                    if interactivePointer && !reduceMotion && !effectiveReduceTransparency,
                       let pt = pointerLocation, bgOpacity > 0.04 {
                        GeometryReader { geo in
                            let ux = max(0, min(1, pt.x / max(1, geo.size.width)))
                            let uy = max(0, min(1, pt.y / max(1, geo.size.height)))
                            RadialGradient(
                                colors: [palette.pointerGlow, .clear],
                                center: UnitPoint(x: ux, y: uy),
                                startRadius: 4,
                                endRadius: 175
                            )
                            .opacity(bgOpacity)
                        }
                        .allowsHitTesting(false)
                    }
                }
                .clipShape(shape)
            }
            .overlay {
                SakuraSolveSweepOverlay(
                    palette: palette,
                    cornerRadius: cornerRadius,
                    trigger: solveSweepToken,
                    staticProgress: staticSolveSweepProgress
                )
            }
            .overlay {
                SakuraOvertakeOverlay(
                    palette: palette,
                    cornerRadius: cornerRadius,
                    trigger: overtakeToken,
                    forceActive: forceOvertakeGlow
                )
            }
            .overlay {
                if showBorder && bgOpacity > 0.02 {
                    ZStack {
                        // Inner refraction hairline (crystal thickness cue)
                        if !effectiveReduceTransparency {
                            innerShape
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [palette.innerRefractionTop, .clear, palette.innerRefractionBottom],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.75
                                )
                                .padding(1)
                        }
                        // Outer directional specular rose-gold rim
                        shape
                            .strokeBorder(
                                LinearGradient(
                                    colors: [palette.specularBright, palette.specularMid, palette.specularShadow],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: palette.highContrast ? 1.35 : 1.0
                            )
                    }
                    .opacity(min(1.0, bgOpacity * 1.08))
                    .allowsHitTesting(false)
                }
            }
            .shadow(
                color: palette.shadowColor.opacity(bgOpacity * (palette.isDark ? 0.72 : 0.95)),
                radius: palette.isDark ? 20 : 18,
                x: 0,
                y: palette.isDark ? 9 : 7
            )
            .onContinuousHover(coordinateSpace: .local) { phase in
                guard interactivePointer && !reduceMotion else { return }
                switch phase {
                case .active(let location):
                    withAnimation(.interactiveSpring(response: 0.22, dampingFraction: 0.85)) {
                        pointerLocation = location
                    }
                case .ended:
                    withAnimation(.easeOut(duration: 0.30)) {
                        pointerLocation = nil
                    }
                }
            }
    }
}

// MARK: - Tier 2 Grounded Content Card (Control Center Sections)

struct SakuraSectionCard<Content: View>: View {
    let title: String?
    let subtitle: String?
    let icon: String?
    let palette: SakuraPalette
    var cornerRadius: CGFloat = 16
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    init(title: String? = nil,
         subtitle: String? = nil,
         icon: String? = nil,
         palette: SakuraPalette,
         cornerRadius: CGFloat = 16,
         padding: CGFloat = 16,
         @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.palette = palette
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.content = content
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 14) {
            if title != nil || icon != nil {
                HStack(alignment: .center, spacing: 8) {
                    if let icon = icon {
                        Image(systemName: icon)
                            .font(.system(size: 13, weight: .light))
                            .foregroundStyle(palette.roseGoldInk)
                            .frame(width: 18)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        if let title = title {
                            Text(title)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(palette.textPrimary)
                        }
                        if let subtitle = subtitle {
                            Text(subtitle)
                                .font(.system(size: 11, weight: .regular))
                                .foregroundStyle(palette.textSecondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            content()
        }
        .padding(padding)
        .background {
            ZStack {
                shape.fill(reduceTransparency ? palette.containerOpaqueFill : palette.containerFill)
                if !reduceTransparency {
                    shape.fill(
                        LinearGradient(
                            colors: [palette.internalSheenTop.opacity(palette.isDark ? 0.65 : 0.72), .clear],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.35)
                        )
                    )
                }
            }
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        palette.isDark ? palette.specularBright.opacity(0.32) : palette.specularBright.opacity(0.85),
                        palette.containerBorder,
                        palette.containerBorder.opacity(0.55)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: palette.highContrast ? 1.25 : 0.9
            )
        }
        .shadow(
            color: palette.shadowColor.opacity(palette.isDark ? 0.45 : 0.85),
            radius: palette.isDark ? 12 : 14,
            x: 0,
            y: palette.isDark ? 6 : 5
        )
    }
}

// MARK: - Interactive Glass Button Styles

struct SakuraGlassButtonStyle: ButtonStyle {
    let palette: SakuraPalette
    var isSelected: Bool = false
    var isCompact: Bool = false

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: isCompact ? 7 : 9, style: .continuous)
        configuration.label
            .font(.system(size: isCompact ? 11.5 : 12.5, weight: .medium))
            .foregroundStyle(isSelected ? palette.sakuraHighlight : palette.textPrimary)
            .padding(.horizontal, isCompact ? 9 : 12)
            .padding(.vertical, isCompact ? 5 : 7)
            .background {
                shape.fill(
                    configuration.isPressed ? palette.controlPressedFill :
                    isSelected ? palette.controlSelectedFill :
                    isHovered ? palette.controlHoverFill : palette.controlFill
                )
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            (isSelected ? palette.sakuraHighlight : palette.specularBright).opacity(isHovered || isSelected ? 0.65 : 0.36),
                            palette.controlBorder
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: isSelected ? 1.1 : 0.85
                )
            }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1.0)
            .animation(reduceMotion ? .none : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.22), value: configuration.isPressed)
            .animation(reduceMotion ? .none : .easeOut(duration: 0.22), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

struct SakuraProminentButtonStyle: ButtonStyle {
    let palette: SakuraPalette
    var isCompact: Bool = false

    @State private var isHovered = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: isCompact ? 7 : 9, style: .continuous)
        configuration.label
            .font(.system(size: isCompact ? 11.5 : 12.5, weight: .semibold))
            .foregroundStyle(palette.prominentButtonInk)
            .padding(.horizontal, isCompact ? 10 : 14)
            .padding(.vertical, isCompact ? 5 : 7.5)
            .background {
                shape.fill(
                    LinearGradient(
                        colors: [
                            palette.prominentButtonTop.opacity(isHovered ? 1.0 : 0.95),
                            palette.prominentButtonBottom
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.55), Color.white.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
            }
            .shadow(color: palette.roseGoldAccent.opacity(palette.isDark ? 0.22 : 0.26), radius: isHovered ? 9 : 5, x: 0, y: 2)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1.0)
            .animation(reduceMotion ? .none : .timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.22), value: configuration.isPressed)
            .animation(reduceMotion ? .none : .easeOut(duration: 0.22), value: isHovered)
            .onHover { isHovered = $0 }
    }
}

// MARK: - Signature Celebratory & Numerical Motion Primitives

struct SakuraSolveSweepOverlay: View {
    let palette: SakuraPalette
    let cornerRadius: CGFloat
    let trigger: Int
    var staticProgress: CGFloat? = nil

    @State private var sweepProgress: CGFloat = -0.6
    @State private var opacity: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let activeProgress = staticProgress ?? sweepProgress
        let activeOpacity = staticProgress != nil ? 1.0 : opacity

        GeometryReader { geo in
            if reduceMotion && staticProgress == nil {
                shape
                    .strokeBorder(palette.roseGoldAccent, lineWidth: 1.8)
                    .opacity(activeOpacity * 0.85)
            } else {
                let width = max(geo.size.width, 140)
                let bandWidth = max(width * 0.36, 96)
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: palette.roseGoldAccent.opacity(palette.isDark ? 0.16 : 0.22), location: 0.28),
                        .init(color: palette.champagneRose.opacity(palette.isDark ? 0.44 : 0.56), location: 0.50),
                        .init(color: SakuraPalette.refSakuraPink.opacity(palette.isDark ? 0.20 : 0.28), location: 0.72),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: bandWidth, height: geo.size.height * 2.2)
                .rotationEffect(.degrees(20))
                .offset(x: activeProgress * (width + bandWidth) - bandWidth * 0.5, y: -geo.size.height * 0.6)
                .opacity(activeOpacity)
                .blendMode(palette.isDark ? .screen : .normal)
            }
        }
        .clipShape(shape)
        .allowsHitTesting(false)
        .onChange(of: trigger) { _ in
            guard staticProgress == nil else { return }
            if reduceMotion {
                withAnimation(.easeInOut(duration: 0.24)) { opacity = 1.0 }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    withAnimation(.easeOut(duration: 0.45)) { opacity = 0 }
                }
            } else {
                sweepProgress = -0.55
                opacity = 1.0
                withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.92)) {
                    sweepProgress = 1.55
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) {
                    withAnimation(.easeOut(duration: 0.34)) {
                        opacity = 0
                    }
                }
            }
        }
    }
}

struct SakuraOvertakeOverlay: View {
    let palette: SakuraPalette
    let cornerRadius: CGFloat
    let trigger: Int
    var forceActive: Bool = false

    @State private var pulse: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let intensity = forceActive ? 0.85 : pulse

        ZStack {
            shape
                .fill(SakuraPalette.refSakuraPink.opacity((palette.isDark ? 0.14 : 0.24) * intensity))
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            SakuraPalette.refSakuraPink.opacity(0.90 * intensity),
                            palette.roseGoldAccent.opacity(0.65 * intensity)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.5
                )
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _ in
            guard !forceActive else { return }
            withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.32, dampingFraction: 0.78)) {
                pulse = 1.0
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                withAnimation(.easeOut(duration: 0.55)) {
                    pulse = 0.0
                }
            }
        }
    }
}

// Smooth tabular numeric interpolation for score and rank updates (macOS 13+)
struct SakuraAnimatedScoreText: View, Animatable {
    var value: Double
    let font: Font
    let color: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text(String(format: "%.2f", value))
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }
}

struct SakuraAnimatedRankText: View, Animatable {
    var value: Double
    let font: Font
    let color: Color

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Text("#\(max(1, Int(value.rounded())))")
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.65)
    }
}

// MARK: - Thin-Stroke Geometric Vector Emblem & Menu Bar Icon (Zero Emojis)

struct SakuraPrismEmblem: View {
    let size: CGFloat
    let strokeColor: Color
    let coreColor: Color

    var body: some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let cx = w / 2
            let cy = h / 2
            let r = min(w, h) * 0.44

            var outer = Path()
            outer.move(to: CGPoint(x: cx, y: cy - r))
            outer.addLine(to: CGPoint(x: cx + r * 0.86, y: cy))
            outer.addLine(to: CGPoint(x: cx, y: cy + r))
            outer.addLine(to: CGPoint(x: cx - r * 0.86, y: cy))
            outer.closeSubpath()

            var inner = Path()
            let ir = r * 0.44
            inner.move(to: CGPoint(x: cx, y: cy - ir))
            inner.addLine(to: CGPoint(x: cx + ir * 0.86, y: cy))
            inner.addLine(to: CGPoint(x: cx, y: cy + ir))
            inner.addLine(to: CGPoint(x: cx - ir * 0.86, y: cy))
            inner.closeSubpath()

            var cross = Path()
            cross.move(to: CGPoint(x: cx, y: cy - r))
            cross.addLine(to: CGPoint(x: cx, y: cy - ir))
            cross.move(to: CGPoint(x: cx, y: cy + ir))
            cross.addLine(to: CGPoint(x: cx, y: cy + r))

            context.fill(inner, with: .color(coreColor.opacity(0.28)))
            context.stroke(outer, with: .color(strokeColor), style: StrokeStyle(lineWidth: max(1.0, size * 0.085), lineJoin: .round))
            context.stroke(inner, with: .color(coreColor), style: StrokeStyle(lineWidth: max(0.85, size * 0.068), lineJoin: .round))
            context.stroke(cross, with: .color(strokeColor.opacity(0.65)), style: StrokeStyle(lineWidth: max(0.75, size * 0.055), lineCap: .round))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

enum SakuraIconography {
    // Crisp 15x15pt thin-stroke template vector icon for the macOS menu bar.
    static func makeMenuBarTemplateImage() -> NSImage {
        let size = NSSize(width: 15, height: 15)
        let image = NSImage(size: size, flipped: false) { rect in
            let cx = rect.midX
            let cy = rect.midY
            let r: CGFloat = 6.0
            let ir: CGFloat = 2.6

            let outer = NSBezierPath()
            outer.move(to: NSPoint(x: cx, y: cy + r))
            outer.line(to: NSPoint(x: cx + r * 0.86, y: cy))
            outer.line(to: NSPoint(x: cx, y: cy - r))
            outer.line(to: NSPoint(x: cx - r * 0.86, y: cy))
            outer.close()
            outer.lineWidth = 1.25
            outer.lineJoinStyle = .round
            NSColor.labelColor.setStroke()
            outer.stroke()

            let inner = NSBezierPath()
            inner.move(to: NSPoint(x: cx, y: cy + ir))
            inner.line(to: NSPoint(x: cx + ir * 0.86, y: cy))
            inner.line(to: NSPoint(x: cx, y: cy - ir))
            inner.line(to: NSPoint(x: cx - ir * 0.86, y: cy))
            inner.close()
            inner.lineWidth = 1.0
            NSColor.labelColor.setFill()
            inner.fill()

            return true
        }
        image.isTemplate = true
        return image
    }
}

// MARK: - Precision Optical Dividers & Status Capsules

struct SakuraHairlineDivider: View {
    let palette: SakuraPalette
    var vertical: Bool = false
    var opacity: Double = 1.0

    var body: some View {
        LinearGradient(
            colors: [.clear, palette.dividerTint, palette.dividerTint, .clear],
            startPoint: vertical ? .top : .leading,
            endPoint: vertical ? .bottom : .trailing
        )
        .frame(width: vertical ? 1 : nil, height: vertical ? nil : 1)
        .opacity(opacity)
    }
}

struct SakuraStatusDot: View {
    let color: Color
    var size: CGFloat = 6.5

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.24))
                .frame(width: size + 4, height: size + 4)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .accessibilityHidden(true)
    }
}

struct SakuraFieldModifier: ViewModifier {
    let palette: SakuraPalette

    func body(content: Content) -> some View {
        content
            .textFieldStyle(.plain)
            .font(.system(size: 12.5))
            .foregroundStyle(palette.textPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.fieldFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(palette.fieldBorder, lineWidth: 0.9)
            )
    }
}

extension View {
    func sakuraFieldStyle(_ palette: SakuraPalette) -> some View {
        modifier(SakuraFieldModifier(palette: palette))
    }

    func sakuraFloatingGlass(cornerRadius: CGFloat, palette: SakuraPalette, tintStrength: Double = 0.08, interactive: Bool = false) -> some View {
        modifier(SakuraNativeFloatingGlassModifier(cornerRadius: cornerRadius, palette: palette, tintStrength: tintStrength, interactive: interactive))
    }
}
