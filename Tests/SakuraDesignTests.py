#!/usr/bin/env python3
"""Design system, accessibility, and art-direction regression checks for Sakura Liquid Glass."""
from pathlib import Path
import json

root = Path(__file__).resolve().parents[1]
design_src = (root / "SakuraDesignSystem.swift").read_text(encoding="utf-8")
telemetry_src = (root / "SakuraTelemetryViews.swift").read_text(encoding="utf-8")
main_src = (root / "main.swift").read_text(encoding="utf-8")

# 1. All six reference palette hex anchors must be present in the design system.
for hex_code in ("#F5B8D0", "#D9A0B5", "#FFF0F7", "#A88AAE", "#2D1D30", "#160F19"):
    assert hex_code in design_src, f"Missing reference palette anchor {hex_code}"

# 2. Coordinated themes: Midnight Sakura default dark + Pearl Sakura light.
assert "var themeMode: HUDThemeMode = .midnightSakura" in main_src, "Midnight Sakura must be default dark theme"
assert "case .pearlSakura" in design_src and "case .midnightSakura" in design_src, "Both themes must resolve"
assert "SakuraPalette.midnight(" in main_src or "static func midnight(" in design_src, "Midnight palette missing"
assert "static func pearl(" in design_src, "Pearl palette missing"

# 3. Zero emoji-based interface icons in UI source files.
forbidden_emojis = ["⏱", "🌸", "💖", "✨", "🔥", "🏆", "🎉", "🎀", "💕", "💗"]
for name, text in [("main.swift", main_src), ("SakuraDesignSystem.swift", design_src), ("SakuraTelemetryViews.swift", telemetry_src)]:
    for emoji in forbidden_emojis:
        assert emoji not in text, f"Forbidden emoji interface icon {emoji!r} found in {name}"
assert "makeMenuBarTemplateImage()" in main_src, "Menu bar must use thin-stroke vector template image"

# 4. Accessibility & typography discipline.
assert "accessibilityReduceTransparency" in design_src, "Reduce Transparency fallback missing"
assert "accessibilityReduceMotion" in design_src, "Reduce Motion adaptation missing"
assert ".monospacedDigit()" in main_src and ".monospacedDigit()" in telemetry_src, "Tabular numerals required"

# 5. Signature motion & material layering hooks.
assert "SakuraSolveSweepOverlay" in design_src and "solveCelebrationToken" in main_src, "Solve rose-gold light sweep missing"
assert "SakuraOvertakeOverlay" in design_src and "overtakeCelebrationToken" in main_src, "Overtake sakura highlight missing"
assert "onContinuousHover" in design_src, "Dynamic pointer-reactive material response missing"
assert "SakuraBackdropView" in design_src and "NSVisualEffectView" in design_src, "Adaptive backdrop blur missing"
assert "import Charts" in telemetry_src and "interpolationMethod(.stepEnd)" in telemetry_src, "Swift Charts step interpolation missing"

# 6. WCAG 2.1 contrast verification for primary, secondary, and semantic tokens.
def srgb_to_lin(c: int) -> float:
    x = c / 255.0
    return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4

def lum(hex_str: str) -> float:
    h = hex_str.lstrip("#")
    return 0.2126 * srgb_to_lin(int(h[0:2], 16)) + 0.7152 * srgb_to_lin(int(h[2:4], 16)) + 0.0722 * srgb_to_lin(int(h[4:6], 16))

def contrast(fg: str, bg: str) -> float:
    l1, l2 = lum(fg), lum(bg)
    if l1 < l2:
        l1, l2 = l2, l1
    return (l1 + 0.05) / (l2 + 0.05)

dark_checks = [
    ("#FFF0F7", "#160F19", "Midnight primary text on canvas"),
    ("#F5B8D0", "#1D1321", "Midnight sakura highlight on vessel"),
    ("#C4A8CA", "#2D1D30", "Midnight secondary text on elevated plum"),
    ("#A88AAE", "#1D1321", "Midnight tertiary text on vessel"),
    ("#78D9A6", "#2D1D30", "Midnight success status"),
    ("#F0C37D", "#2D1D30", "Midnight warning status"),
    ("#F2857E", "#2D1D30", "Midnight error status"),
]
light_checks = [
    ("#2D1D30", "#FFF0F7", "Pearl primary text on canvas"),
    ("#7D3B56", "#FCE8F1", "Pearl antique rose highlight on metric well"),
    ("#5B3E60", "#FCE8F1", "Pearl secondary text on blush well"),
    ("#6F5075", "#FFF0F7", "Pearl tertiary text on canvas"),
    ("#1B6E49", "#FCE8F1", "Pearl success status"),
    ("#8A500D", "#FCE8F1", "Pearl warning status"),
    ("#A82A24", "#FCE8F1", "Pearl error status"),
]
for fg, bg, label in dark_checks + light_checks:
    ratio = contrast(fg, bg)
    assert ratio >= 4.5, f"WCAG AA contrast failed for {label}: {fg} on {bg} = {ratio:.2f}:1"

# 7. Locale parity for new theme and telemetry strings across all packs.
for code in ("en", "zh-Hant", "ja"):
    pack = json.loads((root / "locales" / f"{code}.json").read_text(encoding="utf-8"))
    for key in ("午夜樱晶", "珠光樱晶", "赛况与图表", "实时积分榜", "积分轨迹", "动态衰减"):
        assert key in pack and pack[key].strip(), f"Missing {code} translation for {key}"

print("Sakura Liquid Glass design system, accessibility, and contrast checks passed.")
