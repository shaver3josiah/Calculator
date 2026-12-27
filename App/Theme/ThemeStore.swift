import SwiftUI
import BloomCore

@Observable
final class ThemeStore {
    var spec: ThemeSpec
    var presetNames: [String] = ["cherry", "rose", "peony", "soft", "midnight"]
    var radius: CGFloat = 22
    /// Off: only the tab she is on shows its name.
    var nameEveryTab: Bool = false {
        didSet { JSONStore.shared.set(.tabLabels, nameEveryTab) }
    }
    /// Raw values of the features she has put away (Settings > Features).
    private(set) var hiddenFeatures: Set<String> = Feature.hiddenAtFirst {
        didSet { JSONStore.shared.set(.hiddenFeatures, hiddenFeatures) }
    }

    func shows(_ feature: Feature) -> Bool { !hiddenFeatures.contains(feature.rawValue) }

    func show(_ feature: Feature, _ on: Bool) {
        if on { hiddenFeatures.remove(feature.rawValue) } else { hiddenFeatures.insert(feature.rawValue) }
    }

    var tabs: [BloomTab] { BloomTab.allCases.filter { !hiddenFeatures.contains($0.rawValue) } }

    /// Keypad key silhouette: "soft" (the rounded squares) or "circle".
    /// Read by KeypadButton and the scientific keys; picked in the editor.
    var keyStyle: String = "soft" {
        didSet { JSONStore.shared.set(.keyStyle, keyStyle) }
    }
    /// Screen rotation: automatic, or pinned to portrait/landscape. The didSet
    /// covers every change she makes; launch is covered by BloomApp (init
    /// assignment below doesn't fire didSet).
    var orientation: OrientationPref = .auto {
        didSet {
            JSONStore.shared.set(.orientationPref, orientation.rawValue)
            let pref = orientation
            Task { @MainActor in OrientationLock.apply(pref) }
        }
    }
    /// Her last LIGHT preset, so the dark-mode switch is a true round trip:
    /// moon on → midnight, moon off → exactly the palette she left.
    private var lastLightPreset: String = "cherry" {
        didSet { JSONStore.shared.set(.lightPreset, lastLightPreset) }
    }

    /// True when the current palette is the dark one (preset or a custom set
    /// whose page background is genuinely dark). Drives preferredColorScheme
    /// so system chrome — keyboards, sheets, share panels — matches her page.
    var isDark: Bool {
        if spec.name == "midnight" { return true }
        guard let bg = spec.tokens["bg"] else { return false }
        return ThemeStore.luminance(of: bg) < 0.35
    }

    /// One-tap dark mode. On → midnight; off → the light preset she had.
    var darkModeOn: Bool {
        get { isDark }
        set {
            if newValue {
                if !isDark { setPreset("midnight") }
            } else if isDark {
                setPreset(lastLightPreset)
            }
        }
    }
    // Calc display-card left column visibility (both default on). Same persistence
    // shape as nameEveryTab — a plain Bool file, loaded in init, saved on didSet.
    var showCalcLog: Bool = true {
        didSet { JSONStore.shared.set(.calcLog, showCalcLog) }
    }
    var showChordWheel: Bool = true {
        didSet { JSONStore.shared.set(.chordWheel, showChordWheel) }
    }

    // Motion preferences + first-visit tracking. Kept here because ThemeStore is
    // already injected into every view that needs to gate an animation.
    var motionEnabled: Bool = true { didSet { persistMotion() } }
    var petalsEnabled: Bool = true { didSet { persistMotion() } }
    var shimmerEnabled: Bool = true { didSet { persistMotion() } }
    private var seenTabs: Set<String> = []
    private var discoveredControls: Set<String> = []
    var curtainEpoch: Int = 0   // transient; bumped to fire the petal curtain

    /// Effective gates — a sub-effect is on only when the master switch is too.
    var petalsOn: Bool { motionEnabled && petalsEnabled }
    var shimmerOn: Bool { motionEnabled && shimmerEnabled }

    /// True the first time (ever) a tab is opened; marks it seen and persists.
    func firstVisit(_ tabRaw: String) -> Bool {
        guard !seenTabs.contains(tabRaw) else { return false }
        seenTabs.insert(tabRaw)
        persistMotion()
        return true
    }

    /// First-touch discovery: controls glint until they've been tapped once, ever.
    /// (Drives the `.discoverable` modifier in Motion.swift.)
    func isUndiscovered(_ id: String) -> Bool {
        !discoveredControls.contains(id)
    }

    func discover(_ id: String) {
        guard !discoveredControls.contains(id) else { return }
        discoveredControls.insert(id)
        persistMotion()
    }

    /// Fire the top-down petal curtain (no-op when petals are disabled).
    func triggerCurtain() {
        guard petalsOn else { return }
        curtainEpoch += 1
    }

    private var customTokens: [String: String]

    init() {
        let savedPresetName = JSONStore.shared.get(.theme, as: String.self) ?? "cherry"
        let savedCustom = JSONStore.shared.get(.custom, as: [String: String].self)
        let tokens = savedCustom ?? ThemeStore.presetTokens(for: "cherry")
        customTokens = tokens

        let initialSpec: ThemeSpec
        if savedPresetName == "custom" {
            initialSpec = ThemeSpec(name: "custom", tokens: tokens)
        } else {
            initialSpec = ThemeSpec(name: savedPresetName, tokens: ThemeStore.presetTokens(for: savedPresetName))
        }
        spec = initialSpec
        radius = ThemeStore.parseRadius(initialSpec.tokens["radius"])
        nameEveryTab = JSONStore.shared.get(.tabLabels, as: Bool.self) ?? false
        hiddenFeatures = JSONStore.shared.get(.hiddenFeatures, as: Set<String>.self) ?? Feature.hiddenAtFirst
        showCalcLog = JSONStore.shared.get(.calcLog, as: Bool.self) ?? true
        showChordWheel = JSONStore.shared.get(.chordWheel, as: Bool.self) ?? true
        keyStyle = JSONStore.shared.get(.keyStyle, as: String.self) ?? "soft"
        // Read from the v2 key on purpose: a Portrait lock saved under v1 is what
        // left the app unable to turn, and nothing on screen said why. Starting
        // everyone at Automatic once restores rotation; she can still pin it again.
        orientation = JSONStore.shared.get(.orientationPref, as: String.self)
            .flatMap(OrientationPref.init(rawValue:)) ?? .auto
        JSONStore.shared.remove(.orientation)
        lastLightPreset = JSONStore.shared.get(.lightPreset, as: String.self)
            ?? (savedPresetName != "midnight" && savedPresetName != "custom" ? savedPresetName : "cherry")

        let motion = JSONStore.shared.get(.motion, as: MotionPrefs.self)
        seenTabs = Set(motion?.seenTabs ?? [])   // before the prefs — their didSet persists seenTabs
        discoveredControls = Set(motion?.discovered ?? [])
        motionEnabled = motion?.motion ?? true
        petalsEnabled = motion?.petals ?? true
        shimmerEnabled = motion?.shimmer ?? true
    }

    private func persistMotion() {
        JSONStore.shared.set(.motion, MotionPrefs(
            motion: motionEnabled, petals: petalsEnabled,
            shimmer: shimmerEnabled, seenTabs: Array(seenTabs),
            discovered: Array(discoveredControls)
        ))
    }

    func color(_ token: String) -> Color {
        // accentInk is the accent-as-TEXT role: same as primaryStrong on light
        // palettes, a brighter rose on midnight (deep pink text fails AA on dark
        // surfaces). Older saved custom palettes predate the token — fall back
        // to primaryStrong so their links/labels never render invisible.
        if token == "accentInk", spec.tokens["accentInk"] == nil {
            return color("primaryStrong")
        }
        guard let hex = spec.tokens[token] else { return .clear }
        return Color(hex: hex) ?? .clear
    }

    func setPreset(_ name: String) {
        if name == "custom" {
            spec = ThemeSpec(name: "custom", tokens: customTokens)
        } else {
            spec = ThemeSpec(name: name, tokens: ThemeStore.presetTokens(for: name))
        }
        radius = ThemeStore.parseRadius(spec.tokens["radius"])
        JSONStore.shared.set(.theme, spec.name)
        // Remember any LIGHT home (including a custom light palette she built),
        // so the moon toggle round-trips to exactly what she left.
        if name != "midnight" && !isDark {
            lastLightPreset = name
        }
    }

    /// Relative luminance of a "#RRGGBB" token — used to recognise a custom
    /// palette as dark so the system chrome follows it.
    private static func luminance(of hex: String) -> Double {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt64(s, radix: 16) else { return 1 }
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let r = lin(Double((v >> 16) & 0xFF) / 255)
        let g = lin(Double((v >> 8) & 0xFF) / 255)
        let b = lin(Double(v & 0xFF) / 255)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    func setCustomToken(_ token: String, hex: String) {
        // Editing a color while ON a preset must adopt what's on screen as the
        // starting point — otherwise the first nudge blasts the whole app to a
        // stale saved custom set (edit one petal on midnight, wake up in cherry).
        if spec.name != "custom" {
            customTokens = spec.tokens
        }
        customTokens[token] = hex
        JSONStore.shared.set(.custom, customTokens)
        spec = ThemeSpec(name: "custom", tokens: customTokens)
        radius = ThemeStore.parseRadius(spec.tokens["radius"])
        JSONStore.shared.set(.theme, "custom")
    }

    static let editableTokenOrder: [String] = [
        "bg", "surface", "surfaceSoft", "surface2", "primary", "primaryStrong",
        "deep", "text", "muted", "line", "flowerCenter", "good"
    ]

    static func editableTokenLabel(_ token: String) -> String {
        switch token {
        case "bg": return "Page background"
        case "surface": return "Card surface"
        case "surfaceSoft": return "Keys & panels"
        case "surface2": return "Accent panels"
        case "primary": return "Flower petals"
        case "primaryStrong": return "Strong accent"
        case "deep": return "Headlines"
        case "text": return "Main text"
        case "muted": return "Soft text"
        case "line": return "Borders"
        case "flowerCenter": return "Flower center"
        case "good": return "Growth color"
        default: return token
        }
    }

    private static func parseRadius(_ raw: String?) -> CGFloat {
        guard let raw, let value = Double(raw) else { return 22 }
        return CGFloat(value)
    }

    private static func presetTokens(for name: String) -> [String: String] {
        let base: [String: String] = [
            "shadow": "rgba(176,27,88,.16)",
            "ripple": "rgba(255,255,255,.55)",
            "sh1": "0 1px 2px rgba(66,21,39,.10),0 1px 1px rgba(66,21,39,.06)",
            "radius": "22",
            "good": "#17703B",
            "surface": "#FFFFFF"
        ]
        switch name {
        case "rose":
            return base.merging([
                "bg": "#FDF2F1",
                "surfaceSoft": "#FADDE0",
                "surface2": "#FCEBEC",
                "primary": "#E56A87",
                "primaryStrong": "#CE3E63",
                "deep": "#A11C41",
                "text": "#431B23",
                "muted": "#835862",
                "line": "#F1CBD1",
                "flowerCenter": "#FFC878",
                "shadow": "rgba(161,28,65,.16)"
            ]) { _, new in new }
        case "peony":
            return base.merging([
                "bg": "#FDF1F8",
                "surfaceSoft": "#F9DCEC",
                "surface2": "#FCEAF3",
                "primary": "#E15BA4",
                "primaryStrong": "#C22E85",
                "deep": "#8E1560",
                "text": "#3B1030",
                "muted": "#815571",
                "line": "#EFC8E0",
                "flowerCenter": "#FFC966",
                "shadow": "rgba(142,21,96,.16)"
            ]) { _, new in new }
        case "soft":
            return base.merging([
                "bg": "#FEF7F9",
                "surfaceSoft": "#FBE7ED",
                "surface2": "#FDF1F4",
                "primary": "#EE9DBB",
                "primaryStrong": "#DB6E93",
                "deep": "#B04266",
                "text": "#4A2533",
                "muted": "#82606D",
                "line": "#F4D8E1",
                "flowerCenter": "#FFD488",
                "shadow": "rgba(176,66,102,.14)"
            ]) { _, new in new }
        case "midnight":
            // The dark garden. A warm plum-black — never flat gray — with the
            // petals glowing brighter against the night. primaryStrong is kept
            // DEEP (#C93E77, 4.7:1 under white) so every white-on-accent label
            // in the app still reads without a token sweep; deep flips to a
            // pale rose for headlines; shadows go true black.
            return base.merging([
                "bg": "#1B1118",
                "surface": "#271823",
                "surfaceSoft": "#35222E",
                "surface2": "#2E1C28",
                "primary": "#F58FB8",
                "primaryStrong": "#C93E77",
                "accentInk": "#F58FB8",
                "deep": "#F7C9DD",
                "text": "#F7EAF0",
                "muted": "#C9A3B5",
                "line": "#503548",
                "flowerCenter": "#FFC966",
                "good": "#4FBE86",
                "shadow": "rgba(0,0,0,.55)",
                "ripple": "rgba(255,255,255,.16)"
            ]) { _, new in new }
        default:
            return base.merging([
                "bg": "#FDF2F7",
                "surfaceSoft": "#FBE4EE",
                "surface2": "#FDF0F5",
                "primary": "#F06FA7",
                "primaryStrong": "#E2417F",
                "deep": "#B01B58",
                "text": "#421527",
                "muted": "#885B6D",
                "line": "#F2CEDF",
                "flowerCenter": "#FFC966",
                "shadow": "rgba(176,27,88,.16)"
            ]) { _, new in new }
        }
    }
}

private struct MotionPrefs: Codable {
    var motion: Bool
    var petals: Bool
    var shimmer: Bool
    var seenTabs: [String]
    // Optional so old saved blobs (which lack this field) decode to nil — never crashes.
    var discovered: [String]?
}

extension Color {
    /// Parses "#RRGGBB" and CSS "rgba(r,g,b,a)". The rgba form matters: the
    /// `shadow` token has always been stored that way, so every card shadow in
    /// the app silently resolved to .clear and drew nothing. The design system
    /// specified those soft rose shadows from the start — this is what turns
    /// them on.
    init?(hex: String) {
        var normalized = hex.trimmingCharacters(in: .whitespacesAndNewlines)

        if normalized.lowercased().hasPrefix("rgba(") || normalized.lowercased().hasPrefix("rgb(") {
            guard let open = normalized.firstIndex(of: "("),
                  let close = normalized.lastIndex(of: ")") else { return nil }
            let parts = normalized[normalized.index(after: open)..<close]
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count >= 3,
                  let r = Double(parts[0]), let g = Double(parts[1]), let b = Double(parts[2])
            else { return nil }
            let a = parts.count >= 4 ? (Double(parts[3]) ?? 1) : 1
            self.init(.sRGB, red: r / 255.0, green: g / 255.0, blue: b / 255.0, opacity: a)
            return
        }

        if normalized.hasPrefix("#") {
            normalized.removeFirst()
        }
        guard normalized.count == 6, let value = UInt64(normalized, radix: 16) else {
            return nil
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
