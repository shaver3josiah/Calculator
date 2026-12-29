import SwiftUI
import UIKit
import BloomCore

struct RootView: View {
    @Environment(ThemeStore.self) private var themeStore
    @Environment(HistoryStore.self) private var historyStore
    @Environment(SoundStore.self) private var soundStore
    @Environment(MusicStore.self) private var musicStore
    @Environment(ProjectionStore.self) private var projectionStore
    @Environment(KitchenStore.self) private var kitchenStore
    @Environment(DinnerStore.self) private var dinnerStore
    @State private var isTyping = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var vSize
    @State private var selectedTab: BloomTab = .calc
    @State private var showThemeEditor = false
    @State private var slideForward = true
    @State private var verseMode = false

    // `landscape` is the DEBOUNCED effective orientation, not the raw size class:
    // a rotation only takes effect after a 300ms settle (see scheduleFlip), so
    // tilting the phone near the threshold doesn't thrash between layouts.
    // verticalSizeClass == .compact is iPhone landscape ONLY (iPad landscape stays
    // .regular → landscape never becomes true → iPad keeps portraitBody). portraitBody
    // is byte-for-byte the original body, so portrait can never regress.
    @State private var landscape = false
    @State private var didInitOrientation = false
    @State private var flipGeneration = 0
    /// One nudge per launch when a pinned rotation lock stops the turn she just made.
    @State private var toldAboutLock = false

    var body: some View {
        Group {
            if landscape {
                landscapeBody
            } else {
                portraitBody
            }
        }
        .onAppear {
            // Seed the initial orientation with no delay (launching in landscape
            // shouldn't wait 300ms); subsequent changes go through the debounce.
            if !didInitOrientation {
                landscape = (vSize == .compact)
                didInitOrientation = true
            }
        }
        .onChange(of: vSize) { _, newValue in
            scheduleFlip(to: newValue == .compact)
        }
        // A pinned lock used to be silent: she turned the phone, nothing moved, and
        // the app looked broken. The device still reports the turn, so say why.
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            explainLockIfBlocking(UIDevice.current.orientation)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isTyping = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isTyping = false
        }
        // Budget's "Project it in the garden" handoff: the epoch bump lands here
        // and the tab switch gives ProjectionView fresh identity (the switch
        // branch changes; portrait additionally uses .id(selectedTab)), so
        // GrowPanel's onAppear consumes projectionStore.pendingGrow.
        .onChange(of: projectionStore.jumpToGrowEpoch) { _, _ in
            switchTab(.proj)
        }
        .environment(\.openPage, selectedTab)
        // Hoisted out of the two orientation branches: when `landscape` flips,
        // that whole subtree is rebuilt, and a sheet presented from inside it
        // gets torn down mid-flip (SwiftUI writes false back to the binding).
        // Living on the Group, they survive a rotation — which the orientation
        // lock now makes an everyday event.
        .fullScreenCover(isPresented: historyPresentedBinding) {
            HistoryOverlay()
        }
        .sheet(isPresented: $showThemeEditor) {
            ThemeEditorView()
        }
        .sheet(isPresented: studioPresentedBinding) {
            SoundStudioView()
        }
        .modifier(DinnerPresentations())
        // Never leave her standing on something she just put away.
        .onChange(of: themeStore.hiddenFeatures) { _, _ in
            if !themeStore.tabs.contains(selectedTab) { selectedTab = .calc }
            if !kitchenStore.activeTab.isShown(themeStore) { kitchenStore.activeTab = .dinners }
            if !themeStore.shows(.whiteboard), dinnerStore.mode == .board { dinnerStore.mode = .week }
        }
    }

    /// Dinners has its own X and a return key, and the bar would float over her days.
    private var showsDoneBar: Bool { !(selectedTab == .kitchen && kitchenStore.activeTab == .dinners) }

    private func explainLockIfBlocking(_ device: UIDeviceOrientation) {
        // An open whiteboard turns freely, whatever the pin says.
        guard !toldAboutLock, dinnerStore.openBoard == nil else { return }
        let pref = themeStore.orientation
        let blocked = (pref == .portrait && device.isLandscape) || (pref == .landscape && device.isPortrait)
        guard blocked else { return }
        toldAboutLock = true
        ToastCenter.shared.show(
            title: "Screen is pinned to \(pref.label)",
            message: "To let it turn, tap the gear and set Screen to Automatic."
        )
    }

    /// Debounced portrait⇄landscape switch: only the last change within a 300ms
    /// quiet window is applied, so rapid re-orientation can't flip the UI repeatedly.
    private func scheduleFlip(to want: Bool) {
        // Bump FIRST: an early return must still supersede a pending flip, or
        // rotating back inside the window lets the stale one land face-up.
        flipGeneration &+= 1
        guard want != landscape else { return }
        let generation = flipGeneration
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard generation == flipGeneration else { return }   // superseded by a newer change
            landscape = want
        }
    }

    // Landscape layout — the "bottom nodes on the right" look, for ALL tabs: content
    // fills the height on the left, the tab rail is a vertical strip on the right.
    // Calc shows the scientific keypad (it still clears ≥44pt keys after losing the
    // 68pt rail); every other tab shows its normal scroll view, now with the full
    // landscape height instead of losing it to a bottom bar.
    private var landscapeBody: some View {
        ZStack {
            themeStore.color("bg").ignoresSafeArea()
            if themeStore.petalsOn {
                GlitterDustView().ignoresSafeArea()
            }
            HStack(spacing: 0) {
                landscapeContent
                    // Portrait has this at line ~150. Without it landscape has no
                    // Done key: the decimal pad has no return key, and in landscape
                    // the pad covers the field, so a tap-outside is a guess.
                    .keyboardDoneBar(showsDoneBar)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The rail carries the header buttons too — portrait's top bar
                // doesn't exist here, and the theme editor is the only door to
                // the orientation lock. Without them a landscape lock is a trap.
                VerticalTabRail(
                    selection: $selectedTab,
                    onSelect: switchTab,
                    onSound: { soundStore.isStudioPresented = true },
                    onHistory: { historyStore.isPresented = true },
                    onTheme: { showThemeEditor = true }
                )
            }
            overlays
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    @ViewBuilder
    private var landscapeContent: some View {
        switch selectedTab {
        case .calc:
            ScientificCalcView()
        case .proj:
            ProjectionView()
        case .lists:
            ListsView()
        case .kitchen:
            KitchenView()
        case .tools:
            ToolsView()
        case .budget:
            BudgetView()
        case .music:
            MusicView()
        }
    }

    private var portraitBody: some View {
        ZStack {
            themeStore.color("bg").ignoresSafeArea()
            // Ambient glitter dust behind everything — top band + bottom edge only,
            // so it reads as sparkle around the content, never on it.
            if themeStore.petalsOn {
                GlitterDustView().ignoresSafeArea()
            }
            // iPad readable-column cap: header + content + tab bar stay within 700pt,
            // centered. The bg fill and the overlays are siblings OUTSIDE this cap, so
            // they stay full-bleed edge-to-edge on wide screens. Tab bar is kept inside
            // the column so its buttons sit under the content, thumb-reachable.
            VStack(spacing: 0) {
                header
                content
                    .keyboardDoneBar(showsDoneBar)
                    .id(selectedTab)
                    .transition(contentTransition)
                // On a small phone the tabs riding up over the keyboard would
                // leave no room for the dishes she's typing for.
                if !(isTyping && selectedTab == .kitchen) {
                    BloomTabBar(selection: $selectedTab, onSelect: switchTab, onSwipeUp: swipedUp)
                }
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
            overlays
        }
        // Chrome integrity: the header band, verse ticker, display card, and tab bar
        // are fixed-height jewel layouts designed at standard type size. On a phone
        // with larger Dynamic Type the custom fonts scale up and burst those bands
        // (header text wrapping under the card, verse lines clipping — seen in the
        // field). Cap the app at the standard size so it renders as designed on every
        // device; sheets/covers inherit this through the presentation environment.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .onAppear { _ = themeStore.firstVisit(selectedTab.rawValue) }   // launch tab: seen, no curtain
    }

    private var header: some View {
        // The flower always stays. In verse mode the app name AND the buttons fade
        // out and the ticker owns the full width from the flower to the trailing
        // edge; the if/else swaps the whole subtree so no orphan HStack gap is left
        // behind the flower.
        HStack(spacing: 12) {
            TappableFlower(size: 38, onDoubleTap: toggleVerse)
            if verseMode {
                HeaderVerseTicker()
                    .frame(maxWidth: .infinity)
                    .transition(.opacity)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Hannah's")
                        .font(bloomScript(28))
                        .foregroundStyle(themeStore.color("deep"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    // The whole line or a whole word, never "PROJECTI\u{2026}".
                    ViewThatFits(in: .horizontal) {
                        tagline("CALCULATOR & PROJECTIONS")
                        tagline("CALCULATOR")
                    }
                }
                .transition(.opacity)
                Spacer()
                headerButtons
                    .transition(.opacity)
            }
        }
        // Pin the header band to the ticker's height in BOTH modes so toggling verse
        // mode never jumps the header (the 66pt ticker is taller than the name/buttons).
        .frame(minHeight: HeaderVerseTicker.tickerHeight)
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func tagline(_ text: String) -> some View {
        Text(text)
            .font(bloomBody(9, weight: .semibold))
            .foregroundStyle(themeStore.color("muted"))
            .tracking(1.2)
            .lineLimit(1)
    }

    private var headerButtons: some View {
        HStack(spacing: 10) {
            iconButton(system: "speaker.wave.2", label: "Sounds") {
                soundStore.isStudioPresented = true
            }
            iconButton(system: "clock", label: "History") {
                historyStore.isPresented = true
            }
            iconButton(system: "gearshape", label: "Settings") {
                showThemeEditor = true
            }
        }
    }

    private func iconButton(system: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(themeStore.color("primaryStrong"))
                .frame(width: 44, height: 44)
                .background(themeStore.color("surfaceSoft"))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .discoverable("root.\(system)", cornerRadius: 999)
    }

    @ViewBuilder
    private var content: some View {
        switch selectedTab {
        case .calc:
            CalcView()
        case .proj:
            ProjectionView()
        case .lists:
            ListsView()
        case .kitchen:
            KitchenView()
        case .tools:
            ToolsView()
        case .budget:
            BudgetView()
        case .music:
            MusicView()
        }
    }

    private var overlays: some View {
        ZStack {
            if themeStore.petalsOn {
                PetalCurtainView(trigger: themeStore.curtainEpoch)
                    .allowsHitTesting(false)
            }
            ToastHost()
            PoemOverlay()
            SplashOverlay()
        }
    }

    private func toggleVerse() {
        withAnimation(BloomMotion.springSoft) {
            verseMode.toggle()
        }
        soundStore.play("modeswitch")
    }

    // Outgoing panel glides off, incoming glides in on the expo-out glide token.
    private var contentTransition: AnyTransition {
        guard !reduceMotion, themeStore.motionEnabled else { return .opacity }
        let inEdge: Edge = slideForward ? .trailing : .leading
        let outEdge: Edge = slideForward ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: inEdge).combined(with: .opacity),
            removal: .move(edge: outEdge).combined(with: .opacity)
        )
    }

    private func switchTab(_ tab: BloomTab) {
        slideForward = tabOrder(tab) >= tabOrder(selectedTab)
        if reduceMotion || !themeStore.motionEnabled {
            selectedTab = tab
        } else {
            withAnimation(BloomMotion.glide) { selectedTab = tab }
        }
        // Petal curtain only the first time she ever opens each tab.
        if themeStore.firstVisit(tab.rawValue) {
            themeStore.triggerCurtain()
        }
        guard soundStore.enabled else { return }
        if musicStore.cycleOnTabSwitch, let chord = musicStore.nextCycledChord() {
            musicStore.soundCycledChord(chord)
        } else {
            soundStore.play("modeswitch")
        }
    }

    /// Swiping up on Kitchen goes straight to this week's dinners, whatever
    /// Kitchen page she left open. The other tabs have nothing to pull up.
    private func swipedUp(_ tab: BloomTab) {
        guard tab == .kitchen else { return }
        kitchenStore.activeTab = .dinners
        dinnerStore.openThisWeek()
        if selectedTab != .kitchen { switchTab(.kitchen) }
    }

    private func tabOrder(_ tab: BloomTab) -> Int {
        BloomTab.allCases.firstIndex(of: tab) ?? 0
    }

    private var historyPresentedBinding: Binding<Bool> {
        Binding(
            get: { historyStore.isPresented },
            set: { historyStore.isPresented = $0 }
        )
    }

    private var studioPresentedBinding: Binding<Bool> {
        Binding(
            get: { soundStore.isStudioPresented },
            set: { soundStore.isStudioPresented = $0 }
        )
    }
}
