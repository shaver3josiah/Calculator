import SwiftUI

/// Shared motion tokens from the Bloom design system (see the Motion reference).
/// Durations are seconds; easings are the documented cubic-beziers so the app
/// matches the spec instead of scattering magic numbers across views.
enum BloomMotion {
    static let outlineDraw: Double = 0.72
    static let panelGlide: Double = 0.56
    static let shimmerHalf: Double = 1.7   // 3.4s breathe loop (autoreverses)
    static let glintCount = 3              // idle sweeps per page, then still
    static let dustPlay: Double = 12       // seconds of sparkle per page, then gone

    /// Panel glide — expo-out, cubic-bezier(.16,1,.3,1).
    static let glide = Animation.timingCurve(0.16, 1, 0.3, 1, duration: panelGlide)
    /// Outline draw — cubic-bezier(.35,0,.15,1).
    static let draw = Animation.timingCurve(0.35, 0, 0.15, 1, duration: outlineDraw)
    /// Soft presentation spring shared by toasts, overlays and result reveals.
    static let springSoft = Animation.spring(response: 0.45, dampingFraction: 0.8)
}

/// Feathered clear→white→clear gloss, angled 18° and sized to half the given
/// `full` width. Shared by the idle glint and the per-press echo so they are
/// literally the same band of light — same angle, width and direction; only the
/// `peak` white opacity differs (the press burns brighter). The soft shoulders
/// (feathered stops instead of a hard white middle) make it read as light on a
/// surface, not a printed stripe.
private func glossBand(peak: Double, full: CGFloat) -> some View {
    LinearGradient(
        stops: [
            .init(color: .clear, location: 0),
            .init(color: .white.opacity(peak * 0.3), location: 0.38),
            .init(color: .white.opacity(peak), location: 0.5),
            .init(color: .white.opacity(peak * 0.3), location: 0.62),
            .init(color: .clear, location: 1),
        ],
        startPoint: .leading, endPoint: .trailing
    )
    .frame(width: full * 0.5)
    .rotationEffect(.degrees(18))
}

/// A glossy highlight band that sweeps once across on each `trigger` flip — the
/// brighter, faster echo of the `=` key's idle glint (same 18° band, same
/// left→right direction). `intense` gives the darker-pink keys a brighter
/// shine. Reduce-motion safe.
struct ShimmerSweep: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Bool
    var intense: Bool = false
    var cornerRadius: CGFloat = 12

    @State private var phase: CGFloat = -1.2

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            GeometryReader { geo in
                glossBand(peak: intense ? 0.5 : 0.28, full: geo.size.width)
                    .offset(x: phase * geo.size.width * 1.25)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .allowsHitTesting(false)
            .onChange(of: trigger) { _, _ in
                phase = -1.2
                withAnimation(.easeOut(duration: 0.5)) { phase = 1.2 }
            }
        }
    }
}

/// The signature pink→gold hairline that traces once around a rounded rect on
/// `trigger` change, then settles into a soft presence. This is the app-wide
/// "encircling" language (first used on the mode buttons) — reuse this instead
/// of hand-rolling per-view copies. Gate mounting behind `theme.shimmerOn`.
struct EncircleOutline<Trigger: Equatable>: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Trigger
    var cornerRadius: CGFloat = 12
    var lineWidth: CGFloat = 1
    var settleOpacity: Double = 0.55

    @State private var drawEnd: CGFloat = 0

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .trim(from: 0, to: reduceMotion ? 1 : drawEnd)
            .stroke(
                LinearGradient(
                    colors: [theme.color("primary"), theme.color("flowerCenter")],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
            )
            .opacity(reduceMotion ? settleOpacity * 0.8 : settleOpacity)
            .allowsHitTesting(false)
            // Trace on appear too: sites like the kitchen pill and the QR reveal
            // mount a fresh instance with the new trigger value, so onChange alone
            // would never fire for them.
            .onAppear {
                if reduceMotion { drawEnd = 1 } else { trace() }
            }
            .onChange(of: trigger) { _, _ in
                guard !reduceMotion else { return }
                trace()
            }
    }

    private func trace() {
        drawEnd = 0
        withAnimation(BloomMotion.draw) { drawEnd = 1 }
    }
}

extension EnvironmentValues {
    /// The tab she is on. Idle effects play again each time it changes.
    @Entry var openPage: BloomTab?
}

/// `glossBand` swept across a few times, then nothing. A repeating
/// `keyframeAnimator` redraws every frame even while the band is parked, for as
/// long as the page is open; this one only runs during a sweep.
private struct GlintSweeps: View {
    let peak: Double
    var wait: Double = 0
    let sweep: Double
    let rest: Double
    @State private var sweeps = 0

    var body: some View {
        GeometryReader { geo in
            glossBand(peak: peak, full: geo.size.width)
                .keyframeAnimator(initialValue: CGFloat(-1.1), trigger: sweeps) { view, x in
                    view.offset(x: x * geo.size.width)
                } keyframes: { _ in
                    KeyframeTrack {
                        MoveKeyframe(CGFloat(-1.1))
                        CubicKeyframe(CGFloat(1.1), duration: sweep)
                    }
                }
        }
        .task {
            for _ in 0..<BloomMotion.glintCount {
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                sweeps += 1
                try? await Task.sleep(for: .seconds(sweep + rest))
            }
        }
    }
}

/// Discovery glint: the ambient glint→rest cycle, but with a per-control phase
/// offset so a screen full of undiscovered controls twinkles one at a time
/// instead of flashing in unison. Same feathered band as everything else —
/// a few single sweeps, then it stays still. Reduce-motion safe.
struct DiscoveryShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var cornerRadius: CGFloat = 12
    var phase: Double = 0   // 0…1 stagger; also detunes the period so glints drift apart

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            GlintSweeps(peak: 0.3, wait: 0.3 + phase * 2.9, sweep: 1.0, rest: 2.4)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .allowsHitTesting(false)
        }
    }
}

/// First-touch shimmer: overlays a `DiscoveryShimmer` on a control until it has
/// been tapped once (ever — persisted via ThemeStore.discover). Attach to any
/// Button/tappable; the simultaneous tap marks it discovered without stealing
/// the button's own action. Gated behind `theme.shimmerOn`, and the glinting
/// only *begins* ~10s after she opens a page — the screen stays calm while she's
/// actively using it, then untried things twinkle a few times and rest.
private struct DiscoverableModifier: ViewModifier {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.openPage) private var openPage
    let id: String
    var cornerRadius: CGFloat

    @State private var armed = false
    private static let armDelay: Double = 10

    func body(content: Content) -> some View {
        content
            .overlay {
                if theme.shimmerOn && armed && theme.isUndiscovered(id) {
                    DiscoveryShimmer(cornerRadius: cornerRadius, phase: Self.phase(for: id))
                        .transition(.opacity)
                }
            }
            .simultaneousGesture(TapGesture().onEnded {
                withAnimation(.easeOut(duration: 0.4)) { theme.discover(id) }
            })
            .task(id: openPage) {
                armed = false
                guard theme.isUndiscovered(id) else { return }
                try? await Task.sleep(for: .seconds(Self.armDelay))
                guard !Task.isCancelled else { return }
                withAnimation(.easeIn(duration: 0.6)) { armed = true }
            }
    }

    /// Deterministic 0…1 stagger from the id (stable across launches, unlike hashValue).
    private static func phase(for id: String) -> Double {
        let sum = id.unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
        return Double(sum % 100) / 100.0
    }
}

extension View {
    func discoverable(_ id: String, cornerRadius: CGFloat = 12) -> some View {
        modifier(DiscoverableModifier(id: id, cornerRadius: cornerRadius))
    }
}

/// Shared visible-press feedback: the control sinks (scale + a soft ink wash)
/// on touch-down and springs back on release — tactility you can *see*, matching
/// the keypad's press language. Use on tappables that aren't KeypadButton.
struct TactilePressStyle: ButtonStyle {
    var cornerRadius: CGFloat = 14

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Color.black.opacity(configuration.isPressed ? 0.07 : 0))
            )
            .scaleEffect(configuration.isPressed ? 0.955 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Ambient "jewel glint" for the single hero CTA (the `=` key). Deliberately a
/// low-contrast directional gloss that eases once across — slow in, quick through
/// the middle, soft out — then parks off-screen and rests ~3.9s before the next
/// glint, and after a few it stays still.
/// It is NOT a looping opacity/breathe pulse (the AI-slop "breathing CTA"
/// fingerprint): each cycle is a single glint→rest, never a continuous shimmer.
/// The band itself is feathered (soft shoulders, peak white ≤0.2) so it reads as
/// light on a surface, and a static top-left specular dot gives the key material
/// depth. One element only, gated behind the motion toggle + Reduce Motion, so it
/// reads as specular material, not a status indicator. See the debate in v0.1.19.
struct AmbientShimmer: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var cornerRadius: CGFloat = 12

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            ZStack {
                // Static specular highlight, pinned top-left — pure material depth,
                // never animates.
                RadialGradient(
                    colors: [.white.opacity(0.15), .clear],
                    center: UnitPoint(x: 0.3, y: 0.25),
                    startRadius: 0, endRadius: 20
                )
                GlintSweeps(peak: 0.2, sweep: 1.1, rest: 3.9)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .allowsHitTesting(false)
        }
    }
}
