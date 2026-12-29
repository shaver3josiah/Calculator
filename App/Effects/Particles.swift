import SwiftUI

struct ParticleSpec {
    var seedTime: Double
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var rotation: Double
    var rotationSpeed: Double
    var size: Double
    var colorIndex: Int
    var lifetime: Double
}

private func makeSparkle(index: Int, baseTime: Double) -> ParticleSpec {
    var rng = SeededGenerator(seed: index &* 7919 &+ 13)
    return ParticleSpec(
        seedTime: baseTime + Double.random(in: 0...2.4, using: &rng),
        x: Double.random(in: 0...1, using: &rng),
        y: Double.random(in: 0.16...0.84, using: &rng),
        vx: Double.random(in: -0.35...0.35, using: &rng),
        vy: Double.random(in: -1.1...(-0.3), using: &rng),
        rotation: Double.random(in: 0...360, using: &rng),
        rotationSpeed: Double.random(in: -170...170, using: &rng),
        size: Double.random(in: 6...15, using: &rng),
        colorIndex: index,
        lifetime: Double.random(in: 1.3...2.5, using: &rng)
    )
}

private func timeSeed(_ baseTime: Double) -> Int {
    // Fold the spawn time into the seed so no two bursts match (spec: "never the exact same twice").
    Int(baseTime.truncatingRemainder(dividingBy: 100_000) * 1000)
}

private func makePetal(index: Int, baseTime: Double, originX: Double, originY: Double) -> ParticleSpec {
    var rng = SeededGenerator(seed: index &* 4451 &+ timeSeed(baseTime))
    let angle = Double(index) / 24.0 * 2 * .pi + Double.random(in: -0.35...0.35, using: &rng)
    return ParticleSpec(
        seedTime: baseTime,
        x: originX,
        y: originY,
        vx: cos(angle) * Double.random(in: 0.5...1.1, using: &rng),
        vy: sin(angle) * Double.random(in: 0.5...1.1, using: &rng),
        rotation: Double.random(in: 0...360, using: &rng),
        rotationSpeed: Double.random(in: -220...220, using: &rng),
        size: Double.random(in: 8...16, using: &rng),
        colorIndex: index,
        lifetime: Double.random(in: 0.95...1.65, using: &rng)
    )
}

private func makeBloomPetal(index: Int, baseTime: Double) -> ParticleSpec {
    var rng = SeededGenerator(seed: index &* 3307 &+ timeSeed(baseTime))
    let spread = Double.random(in: -0.42...0.42, using: &rng)
    return ParticleSpec(
        seedTime: baseTime + Double.random(in: 0...0.12, using: &rng),
        x: 0.5 + spread * 0.5,
        y: 0.62,
        vx: spread + Double.random(in: -0.15...0.15, using: &rng),
        vy: -Double.random(in: 0.55...1.0, using: &rng),   // upward — rises out from behind the card
        rotation: Double.random(in: 0...360, using: &rng),
        rotationSpeed: Double.random(in: -120...120, using: &rng),
        size: Double.random(in: 9...16, using: &rng),
        colorIndex: index,
        lifetime: Double.random(in: 1.1...1.7, using: &rng)
    )
}

private func makeCurtainPetal(index: Int, baseTime: Double) -> ParticleSpec {
    var rng = SeededGenerator(seed: index &* 6151 &+ timeSeed(baseTime))
    return ParticleSpec(
        seedTime: baseTime + Double.random(in: 0...0.35, using: &rng),
        x: Double.random(in: 0.04...0.96, using: &rng),
        y: 0,
        vx: 0,
        vy: 0,
        rotation: Double.random(in: 0...(2 * .pi), using: &rng),   // used as sway phase
        rotationSpeed: Double.random(in: -35...35, using: &rng),   // barely spins
        size: Double.random(in: 9...16, using: &rng),
        colorIndex: index,
        lifetime: Double.random(in: 1.25...1.95, using: &rng)
    )
}

/// Mostly pink with the occasional gold petal (~14%).
private func petalToken(_ index: Int) -> String {
    if index % 7 == 0 { return "flowerCenter" }
    return index % 2 == 0 ? "primary" : "primaryStrong"
}

private func makeRainDrop(index: Int, baseTime: Double) -> ParticleSpec {
    var rng = SeededGenerator(seed: index &* 2609 &+ 5)
    return ParticleSpec(
        seedTime: baseTime - Double.random(in: 0...5, using: &rng),
        x: Double.random(in: 0...1, using: &rng),
        y: 0,
        vx: 0,
        vy: 0,
        rotation: Double.random(in: 0...360, using: &rng),
        rotationSpeed: Double.random(in: -55...55, using: &rng),
        size: Double.random(in: 10...19, using: &rng),
        colorIndex: index,
        lifetime: Double.random(in: 3.6...6.2, using: &rng)
    )
}

private func drawPetal(_ ctx: inout GraphicsContext, spec: ParticleSpec, x: Double, y: Double, rotationDeg: Double, alpha: Double, color: Color) {
    var layer = ctx
    layer.opacity = alpha
    layer.translateBy(x: x, y: y)
    layer.rotate(by: .degrees(rotationDeg))
    let rect = CGRect(x: -spec.size / 2, y: -spec.size / 3, width: spec.size, height: spec.size * 0.66)
    layer.fill(Path(ellipseIn: rect), with: .color(color))
}

struct SparkleFieldView: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let colorTokens: [String]

    private static let poolSize = 24
    @State private var pool: [ParticleSpec] = []
    @State private var baseTime: Double = 0

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation) { context in
                Canvas { ctx, size in
                    let now = context.date.timeIntervalSinceReferenceDate
                    for spec in pool {
                        let cycle = spec.lifetime + 0.6
                        let elapsed = (now - spec.seedTime).truncatingRemainder(dividingBy: cycle)
                        guard elapsed >= 0, elapsed < spec.lifetime else { continue }
                        let t = elapsed / spec.lifetime
                        let px = spec.x * size.width + spec.vx * elapsed * 60
                        let py = spec.y * size.height + spec.vy * elapsed * 60
                        let alpha = 1.0 - t
                        let rot = spec.rotation + spec.rotationSpeed * elapsed
                        let token = colorTokens[spec.colorIndex % max(colorTokens.count, 1)]
                        drawPetal(&ctx, spec: spec, x: px, y: py, rotationDeg: rot, alpha: alpha, color: theme.color(token))
                    }
                }
            }
            .onAppear(perform: seed)
        }
    }

    private func seed() {
        guard pool.isEmpty else { return }
        let now = Date.timeIntervalSinceReferenceDate
        baseTime = now
        pool = (0..<Self.poolSize).map { makeSparkle(index: $0, baseTime: now) }
    }
}

/// Celebration burst — fires only on `trigger` change, not on appear.
/// The timeline is paused whenever no petals are alive: an always-running
/// `TimelineView(.animation)` redraws its Canvas every frame forever, and with
/// several mounted at once that main-thread churn made taps feel sticky.
struct PetalBurstView: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Int
    let originX: Double
    let originY: Double

    private static let count = 24
    private static let maxAge: Double = 1.8   // longest lifetime + margin
    @State private var pool: [ParticleSpec] = []
    @State private var active = false
    @State private var generation = 0

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation(minimumInterval: nil, paused: !active)) { context in
                Canvas { ctx, size in
                    let now = context.date.timeIntervalSinceReferenceDate
                    for spec in pool {
                        let age = now - spec.seedTime
                        guard age >= 0, age < spec.lifetime else { continue }
                        let t = age / spec.lifetime
                        let ease = 1 - pow(1 - t, 2)
                        let px = spec.x * size.width + spec.vx * ease * 140
                        let py = spec.y * size.height + spec.vy * ease * 140 + 60 * t * t
                        let alpha = 1.0 - t
                        let rot = spec.rotation + spec.rotationSpeed * age
                        drawPetal(&ctx, spec: spec, x: px, y: py, rotationDeg: rot, alpha: alpha, color: theme.color(petalToken(spec.colorIndex)))
                    }
                }
            }
            .onChange(of: trigger) { _, _ in spawnBurst() }
        }
    }

    private func spawnBurst() {
        guard trigger > 0 else { return }
        let now = Date.timeIntervalSinceReferenceDate
        pool = (0..<Self.count).map { makePetal(index: $0, baseTime: now, originX: originX, originY: originY) }
        wake()
    }

    /// Run the timeline only while petals live; a newer burst extends the window.
    private func wake() {
        active = true
        generation += 1
        let expected = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maxAge) {
            if generation == expected { active = false }
        }
    }
}

/// Result bloom — petals rise up out from behind the display when a calc lands.
/// Placed behind the display card so they only peek out around its edges.
struct ResultBloomView: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Int

    private static let count = 12
    private static let maxAge: Double = 2.0   // seed offset + longest lifetime
    @State private var pool: [ParticleSpec] = []
    @State private var active = false
    @State private var generation = 0

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation(minimumInterval: nil, paused: !active)) { context in
                Canvas { ctx, size in
                    let now = context.date.timeIntervalSinceReferenceDate
                    for spec in pool {
                        let age = now - spec.seedTime
                        guard age >= 0, age < spec.lifetime else { continue }
                        let t = age / spec.lifetime
                        let glide = 1 - pow(1 - t, 3)   // expo-out, matches the glide token
                        let px = spec.x * size.width + spec.vx * glide * 120
                        let py = spec.y * size.height + spec.vy * glide * 170
                        let alpha = (1 - t) * 0.9
                        let rot = spec.rotation + spec.rotationSpeed * age
                        drawPetal(&ctx, spec: spec, x: px, y: py, rotationDeg: rot, alpha: alpha, color: theme.color(petalToken(spec.colorIndex)))
                    }
                }
            }
            .onChange(of: trigger) { _, _ in spawn() }
        }
    }

    private func spawn() {
        guard trigger > 0 else { return }
        let now = Date.timeIntervalSinceReferenceDate
        pool = (0..<Self.count).map { makeBloomPetal(index: $0, baseTime: now) }
        active = true
        generation += 1
        let expected = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maxAge) {
            if generation == expected { active = false }
        }
    }
}

/// Soft petal curtain that drifts down over the seam on a mode change.
/// One-shot per `trigger` change; petals sway on an S-path and barely spin.
struct PetalCurtainView: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Int

    private static let count = 16
    private static let maxAge: Double = 2.5   // 0.35 stagger + 1.95 lifetime + margin
    @State private var pool: [ParticleSpec] = []
    @State private var active = false
    @State private var generation = 0

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation(minimumInterval: nil, paused: !active)) { context in
                Canvas { ctx, size in
                    let now = context.date.timeIntervalSinceReferenceDate
                    for spec in pool {
                        let age = now - spec.seedTime
                        guard age >= 0, age < spec.lifetime else { continue }
                        let t = age / spec.lifetime
                        let px = spec.x * size.width + sin(t * .pi * 2 + spec.rotation) * 22
                        let py = -30 + t * (size.height + 60)
                        let alpha = sin(t * .pi) * 0.7   // fade in, then out
                        let rot = spec.rotation * 57 + spec.rotationSpeed * age
                        drawPetal(&ctx, spec: spec, x: px, y: py, rotationDeg: rot, alpha: alpha, color: theme.color(petalToken(spec.colorIndex)))
                    }
                }
            }
            .onChange(of: trigger) { _, _ in spawn() }
        }
    }

    private func spawn() {
        let now = Date.timeIntervalSinceReferenceDate
        pool = (0..<Self.count).map { makeCurtainPetal(index: $0, baseTime: now) }
        active = true
        generation += 1
        let expected = generation
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maxAge) {
            if generation == expected { active = false }
        }
    }
}

struct PetalRainView: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let count = 22
    @State private var pool: [ParticleSpec] = []

    var body: some View {
        if reduceMotion {
            Color.clear
        } else {
            TimelineView(.animation) { context in
                Canvas { ctx, size in
                    let now = context.date.timeIntervalSinceReferenceDate
                    for spec in pool {
                        let elapsed = (now - spec.seedTime).truncatingRemainder(dividingBy: spec.lifetime)
                        let clamped = elapsed < 0 ? elapsed + spec.lifetime : elapsed
                        let t = clamped / spec.lifetime
                        let px = spec.x * size.width + sin(t * 6 + spec.rotation) * 18
                        let py = t * (size.height + 40) - 20
                        let rot = spec.rotation + spec.rotationSpeed * clamped
                        let token = ["primary", "primaryStrong"][spec.colorIndex % 2]
                        drawPetal(&ctx, spec: spec, x: px, y: py, rotationDeg: rot, alpha: 0.85, color: theme.color(token))
                    }
                }
            }
            .onAppear(perform: seed)
        }
    }

    private func seed() {
        guard pool.isEmpty else { return }
        let now = Date.timeIntervalSinceReferenceDate
        pool = (0..<Self.count).map { makeRainDrop(index: $0, baseTime: now) }
    }
}

/// Ambient glitter dust: a handful of tiny gold/pink motes that twinkle and
/// drift in the top band (behind the header) and along the bottom edge — the
/// tasteful spots where no content lives. One Canvas at 30fps, mounted once in
/// RootView. It plays for a moment on each page, fades, and unmounts, so a page
/// left open costs nothing. Gate behind
/// `theme.petalsOn`; reduce-motion renders nothing.
struct GlitterDustView: View {
    @Environment(ThemeStore.self) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openPage) private var openPage
    @State private var playing = false

    var body: some View {
        ZStack {
            if playing && !reduceMotion { dust.transition(.opacity) }
        }
        .allowsHitTesting(false)
        .task(id: openPage) {
            withAnimation(.easeIn(duration: 0.6)) { playing = true }
            try? await Task.sleep(for: .seconds(BloomMotion.dustPlay))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 1.5)) { playing = false }
        }
    }

    private var dust: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            Canvas { ctx, size in
                let now = context.date.timeIntervalSinceReferenceDate
                for spec in Self.motes {
                    let cycle = spec.lifetime
                    var t = ((now - spec.seedTime).truncatingRemainder(dividingBy: cycle)) / cycle
                    if t < 0 { t += 1 }
                    // Twinkle in and out; drift up a touch and sway sideways.
                    let alpha = pow(sin(t * .pi), 2) * 0.5
                    guard alpha > 0.02 else { continue }
                    let px = spec.x * size.width + sin(t * .pi * 2 + spec.rotation) * 6
                    let py = spec.y * size.height - t * 14
                    let token = spec.colorIndex % 3 == 0 ? "primary" : "flowerCenter"
                    drawMote(&ctx, spec: spec, x: px, y: py, alpha: alpha,
                             color: theme.color(token), star: spec.colorIndex % 2 == 0)
                }
            }
        }
    }

    private func drawMote(_ ctx: inout GraphicsContext, spec: ParticleSpec, x: Double, y: Double, alpha: Double, color: Color, star: Bool) {
        var layer = ctx
        layer.opacity = alpha
        layer.translateBy(x: x, y: y)
        let r = spec.size / 2
        if star {
            // Thin four-point twinkle: two crossed slivers.
            layer.fill(Path(ellipseIn: CGRect(x: -r, y: -r * 0.22, width: r * 2, height: r * 0.44)), with: .color(color))
            layer.fill(Path(ellipseIn: CGRect(x: -r * 0.22, y: -r, width: r * 0.44, height: r * 2)), with: .color(color))
        } else {
            layer.fill(Path(ellipseIn: CGRect(x: -r * 0.6, y: -r * 0.6, width: r * 1.2, height: r * 1.2)), with: .color(color))
        }
    }

    // Fixed, not @State seeded in onAppear, so the Canvas has its motes from the first frame.
    private static let motes: [ParticleSpec] = {
        let now = Date.timeIntervalSinceReferenceDate
        return (0..<14).map { index in
            var rng = SeededGenerator(seed: index &* 5381 &+ 97)
            let topBand = index % 10 < 7   // most sparkle up by the header
            return ParticleSpec(
                seedTime: now - Double.random(in: 0...8, using: &rng),
                x: Double.random(in: 0.03...0.97, using: &rng),
                y: topBand ? Double.random(in: 0.015...0.14, using: &rng)
                           : Double.random(in: 0.87...0.965, using: &rng),
                vx: 0,
                vy: 0,
                rotation: Double.random(in: 0...(2 * .pi), using: &rng),
                rotationSpeed: 0,
                size: Double.random(in: 4...8, using: &rng),
                colorIndex: index,
                lifetime: Double.random(in: 4.5...8.5, using: &rng)
            )
        }
    }()
}

/// AC's sweep: the number she cleared drifts left, blurs, and breaks into a gust
/// of petals while the fresh "0" fades in behind it — wiping the slate reads as a
/// breath out, not a blink. Apply to the result row: `.clearSweep(...)`.
/// Reduce Motion / motion off: no ghost, no petals, the row just updates.
extension View {
    func clearSweep(trigger: Int, text: String, font: Font, color: Color) -> some View {
        modifier(ClearSweepModifier(trigger: trigger, text: text, font: font, color: color))
    }
}

private struct ClearSweepModifier: ViewModifier {
    @Environment(ThemeStore.self) private var theme
    @Environment(SoundStore.self) private var sound
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let trigger: Int
    let text: String
    let font: Font
    let color: Color

    @State private var ghost: String?
    @State private var gone = false
    @State private var hideRow = false
    @State private var textWidth: CGFloat = 0
    @State private var pool: [ParticleSpec] = []
    @State private var active = false
    @State private var generation = 0

    private static let petals = 18
    private static let maxAge: Double = 1.2   // 0.18 stagger + 0.95 lifetime + margin

    func body(content: Content) -> some View {
        content
            .opacity(hideRow ? 0 : 1)
            .overlay(alignment: .bottomTrailing) {
                ZStack(alignment: .bottomTrailing) {
                    if let ghost {
                        Text(ghost)
                            .font(font)
                            .foregroundStyle(color)
                            .lineLimit(1)
                            .minimumScaleFactor(0.2)   // match the portrait row, which shrinks big values to fit
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
                            .scaleEffect(gone ? 0.86 : 1, anchor: .trailing)
                            .offset(x: gone ? -64 : 0, y: gone ? -8 : 0)
                            .blur(radius: gone ? 10 : 0)
                            .opacity(gone ? 0 : 1)
                    }
                    if theme.petalsOn {
                        TimelineView(.animation(minimumInterval: nil, paused: !active)) { context in
                            Canvas { ctx, size in
                                let now = context.date.timeIntervalSinceReferenceDate
                                // spec.x is a fraction of the cleared number's width,
                                // measured live, so petals leave from its actual digits.
                                let left = size.width - Double(textWidth)
                                for spec in pool {
                                    let age = now - spec.seedTime
                                    guard age >= 0, age < spec.lifetime else { continue }
                                    let t = age / spec.lifetime
                                    let gust = 1 - pow(1 - t, 2)
                                    let px = left + spec.x * Double(textWidth) + spec.vx * gust * 150
                                    let py = size.height * spec.y + spec.vy * gust * 70 + sin(t * .pi * 2 + spec.rotation) * 6
                                    let alpha = t < 0.15 ? t / 0.15 : (1 - t) / 0.85
                                    let rot = spec.rotation + spec.rotationSpeed * age
                                    drawPetal(&ctx, spec: spec, x: px, y: py, rotationDeg: rot, alpha: alpha, color: theme.color(petalToken(spec.colorIndex)))
                                }
                            }
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.9), trigger: trigger) { _, _ in sound.hapticsEnabled }
            .onChange(of: trigger) { _, _ in sweep() }
    }

    private func sweep() {
        guard theme.motionEnabled, !reduceMotion, !text.isEmpty else { return }
        generation += 1
        let expected = generation
        // Show the old number exactly where it sat, hide the row's fresh "0" under it.
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) {
            ghost = text
            gone = false
            hideRow = true
        }
        withAnimation(.easeIn(duration: 0.42)) { gone = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            guard generation == expected else { return }
            withAnimation(.easeOut(duration: 0.3)) { hideRow = false }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if generation == expected { ghost = nil }
        }
        guard theme.petalsOn else { return }
        let now = Date.timeIntervalSinceReferenceDate
        pool = (0..<Self.petals).map { makeSweepPetal(index: $0, baseTime: now) }
        active = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.maxAge) {
            if generation == expected { active = false }
        }
    }
}

/// A petal that peels off the cleared number and rides a gust to the left.
private func makeSweepPetal(index: Int, baseTime: Double) -> ParticleSpec {
    var rng = SeededGenerator(seed: index &* 5153 &+ timeSeed(baseTime))
    let x = Double.random(in: 0.05...0.95, using: &rng)
    return ParticleSpec(
        // Digits on the left peel first, so the gust visibly travels along the number.
        seedTime: baseTime + x * 0.18,
        x: x,
        y: Double.random(in: 0.35...0.8, using: &rng),
        vx: -Double.random(in: 0.55...1.15, using: &rng),
        vy: -Double.random(in: 0.1...0.9, using: &rng),
        rotation: Double.random(in: 0...360, using: &rng),
        rotationSpeed: Double.random(in: -260...260, using: &rng),
        size: Double.random(in: 7...13, using: &rng),
        colorIndex: index,
        lifetime: Double.random(in: 0.7...0.95, using: &rng)
    )
}

struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(bitPattern: Int64(seed)) &+ 0x9E3779B97F4A7C15
    }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
