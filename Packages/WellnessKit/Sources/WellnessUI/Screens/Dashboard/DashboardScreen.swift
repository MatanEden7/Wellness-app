import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores
import WellnessWidgetsUI

private enum DashboardTimeframe: String {
    case day, week
}

public struct DashboardScreen: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(\.homeNow) private var homeNow
    @Environment(ProfileFeatureStore.self) private var profileStore
    @Environment(\.proFeatures) private var proFeatures
    @Environment(MealFeatureStore.self) private var mealStore
    @Environment(WorkoutFeatureStore.self) private var workoutStore
    @Environment(SleepFeatureStore.self) private var sleepStore
    @Environment(CalendarFeatureStore.self) private var calendarStore
    @Environment(AnalyticsFeatureStore.self) private var analyticsStore
    @Environment(HealthFeatureStore.self) private var health
    /// Hidden areas (L14) leave Home: their cards, tiles and banners.
    @Environment(\.areaChoices) private var areas

    @Environment(\.scenePhase) private var scenePhase

    /// The one Day/Week mode for the whole app (GAP-6); every section reads
    /// this key rather than keeping its own.
    @AppStorage("global_timeframe_mode") private var timeframeRaw = "day"
    /// Bumped on foreground and at midnight so range data and "today" refresh
    /// instead of freezing at first appearance (UI-10).
    @State private var refreshTick = 0
    @State private var showWeightSheet = false

    @State private var rangeMeals: [Meal] = []
    @State private var rangeSessions: [WorkoutSession] = []
    @State private var rangeSleep: [SleepEntry] = []
    @State private var yesterdaySleep: [SleepEntry] = []

    private var timeframe: DashboardTimeframe {
        DashboardTimeframe(rawValue: timeframeRaw) ?? .day
    }

    public init() {}

    // MARK: - Custom Home (F6, FEATURE_BRIEFS §25)

    @Environment(\.laterFeatures) private var laterFeatures
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Tests count how often Home's body runs (nil in the app).
    @Environment(\.homeBodyProbe) private var bodyProbe
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(AppRouter.self) private var router: AppRouter?
    @Environment(WaterFeatureStore.self) private var waterStore: WaterFeatureStore?
    @Environment(FastingFeatureStore.self) private var fastingStore: FastingFeatureStore?
    @Environment(BodyWeightFeatureStore.self) private var weightStore: BodyWeightFeatureStore?
    /// The stored layout (JSON); empty = the default Home.
    @AppStorage(Preferences.homeLayoutKey) private var layoutText = ""
    /// Tests: a layout that never touches the stored one.
    @State private var fixedLayout: HomeLayout?
    @State private var editing = false
    @State private var currentPage: Int? = 0
    @State private var showsGallery = false
    @State private var confirmsReset = false
    @State private var renamingPage: Int?
    /// A page with widgets waiting for "Delete page?".
    @State private var deletingPage: Int?
    @State private var pageName = ""
    @State private var settingsKind: HomeCardKind?
    /// The widget being dragged, and the gap it hovers over.
    @State private var draggedKind: HomeCardKind?
    /// The layout before the last remove, for "Undo".
    @State private var undo: HomeUndo?
    /// Each page's scroll position and extent, for auto-scroll while dragging. Not
    /// observed: scrolling writes it every frame and must not redraw Home.
    @State private var scrollTracker = HomeScrollTracker()
    @State private var layoutCache = HomeLayoutCache()
    /// Bumped by auto-scroll so the new position reaches the scroll view.
    @State private var scrollTick = 0
    @State private var autoScroll = 0
    @State private var targetedGap: HomeDropTarget?
    /// The daily series behind the widgets' trend lines (`loadRangeData`).
    @State private var history = HomeWidgetHistory()
    // Haptics: entering edit mode, picking a widget up, dropping it.
    @State private var editTick = 0
    @State private var pickUpTick = 0
    @State private var dropTick = 0

    /// Tests and previews: Home with `layout` (never stored), optionally in edit mode.
    init(previewLayout: HomeLayout?, editing: Bool = false, page: Int = 0) {
        _fixedLayout = State(initialValue: previewLayout)
        _editing = State(initialValue: editing)
        _currentPage = State(initialValue: page)
    }

    /// The editor is built in (`ReleaseScope.showsHomeEditor`). Off: today's Home with
    /// its combined cards, exactly as it has always been.
    private var editorOn: Bool { laterFeatures.homeEditor }

    private var layout: HomeLayout {
        guard editorOn else { return .classic }
        return fixedLayout ?? layoutCache.layout(for: layoutText)
    }

    private var homeContext: HomeContext {
        var pro = proFeatures
        pro.customHome = pro.customHome && editorOn
        return HomeContext(areas: areas, pro: pro, waterBuiltIn: laterFeatures.waterTracking,
                           waterShown: waterShown, fastingShown: fastingShown)
    }

    @AppStorage(Preferences.waterTrackingEnabledKey) private var waterShown = false
    @AppStorage(Preferences.fastingShownKey) private var fastingShown = true
    @AppStorage("health_prompt_dismissed") private var healthPromptDismissed = false

    private var cardFacts: HomeCardFacts {
        HomeCardFacts(
            hasProfile: profileStore.profile != nil,
            healthHasData: !health.today.isEmpty,
            healthConnectOffered: health.isAvailable && !health.isEnabled && !healthPromptDismissed,
            insightsShown: !analyticsStore.insights.isEmpty || analyticsStore.insightReadiness?.isLearning == true)
    }

    private var pages: [ResolvedHomePage] { layout.resolved(homeContext) }

    private var pageIndex: Int {
        min(max(currentPage ?? 0, 0), pages.count - 1)
    }

    private func save(_ new: HomeLayout) {
        if fixedLayout != nil { fixedLayout = new; return }
        layoutText = new.isStandard ? "" : new.encoded()
    }

    /// Layout changes spring into place, like the iPhone home screen (a plain fade
    /// with Reduce Motion).
    private func change(_ new: HomeLayout) {
        guard new != layout else { return }
        withAnimation(layoutAnimation) { save(new) }
    }

    private var layoutAnimation: Animation { HomeMotion.layout(reduceMotion: reduceMotion) }

    /// Removes a widget and offers "Undo" for a few seconds.
    private func remove(_ kind: HomeCardKind) {
        let before = layout
        change(layout.removing(kind))
        dropTick += 1
        withAnimation(layoutAnimation) { undo = HomeUndo(layout: before, kind: kind) }
    }

    private func startEditing() {
        guard editorOn, !editing else { return }
        editTick += 1
        withAnimation(layoutAnimation) { editing = true }
    }

    private func stopEditing() {
        draggedKind = nil
        targetedGap = nil
        autoScroll = 0
        undo = nil
        dropTick += 1
        withAnimation(layoutAnimation) { editing = false }
    }

    public var body: some View {
        let _ = bodyProbe?.tick()
        Group {
            if pages.count > 1 {
                pager
            } else {
                pageView(pages[0])
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if editing { editTopBar }
        }
        // An overlay, not a safe-area inset (the inset didn't reach the paged scroll
        // views): each page adds its own bottom margin to clear it.
        .overlay(alignment: .bottom) {
            if editorOn { bottomControls }
        }
        .overlay(alignment: .bottom) {
            if let undo, editing {
                HomeUndoToast(title: HomeCardCopy.title(undo.kind)) {
                    change(undo.layout)
                    dropTick += 1
                    withAnimation(layoutAnimation) { self.undo = nil }
                }
                .padding(.bottom, 24)
                .transition(HomeMotion.toast(reduceMotion: reduceMotion))
                .task(id: undo.id) {
                    try? await Task.sleep(for: .seconds(5))
                    guard !Task.isCancelled else { return }
                    withAnimation(layoutAnimation) { self.undo = nil }
                }
            }
        }
        .task(id: autoScroll) { await runAutoScroll() }
        .environment(\.homeWidgetPalette, widgetPalette)
        .sheet(isPresented: $showWeightSheet) {
            BodyWeightSheet { refreshTick += 1 }
        }
        .sheet(isPresented: $showsGallery) {
            HomeGallerySheet(
                kinds: HomeCardKind.allCases.filter { homeContext.availability($0) != .hidden },
                placed: Set(pages.flatMap(\.cards).map(\.kind)),
                locked: { kind in
                    if case .locked(let feature) = homeContext.availability(kind) { return feature }
                    return nil
                },
                onAdd: { kind in
                    change(layout.adding(kind, toPage: pages[pageIndex].index))
                    dropTick += 1
                },
                preview: { kind in
                    if kind.isCombined {
                        VStack(spacing: 16) { classicContent(ResolvedHomeCard(kind: kind)) }
                            .allowsHitTesting(false)
                    } else {
                        widgetBody(ResolvedHomeCard(kind: kind), width: .half, interactive: false)
                    }
                })
            .environment(\.homeWidgetPalette, widgetPalette)
        }
        .sheet(item: Binding(get: { settingsKind.map(HomeSettingsTarget.init) }, set: { settingsKind = $0?.kind })) { target in
            HomeWidgetSettingsSheet(kind: target.kind, options: layout.card(target.kind)?.options ?? .standard,
                                    onChange: { options in change(layout.settingOptions(target.kind, options)) },
                                    preview: { options in
                                        widgetBody(ResolvedHomeCard(kind: target.kind, options: options),
                                                   width: .full, interactive: false)
                                    })
            .environment(\.homeWidgetPalette, widgetPalette)
        }
        .confirmationDialog(Text("homeResetTitle", bundle: .module), isPresented: $confirmsReset, titleVisibility: .visible) {
            Button(String(localized: "homeResetConfirm", bundle: .module), role: .destructive) {
                change(.standard)
                currentPage = 0
            }
        } message: {
            Text("homeResetMessage", bundle: .module)
        }
        .confirmationDialog(Text("homeDeletePageTitle", bundle: .module), isPresented: Binding(
            get: { deletingPage != nil }, set: { if !$0 { deletingPage = nil } }), titleVisibility: .visible) {
            Button(String(localized: "homeDeletePage", bundle: .module), role: .destructive) {
                if let page = deletingPage { deletePage(page) }
                deletingPage = nil
            }
        } message: {
            Text("homeDeletePageMessage", bundle: .module)
        }
        .alert(Text("homeRenamePage", bundle: .module), isPresented: Binding(
            get: { renamingPage != nil }, set: { if !$0 { renamingPage = nil } })) {
            TextField(String(localized: "homePageName", bundle: .module), text: $pageName)
            Button(String(localized: "save", bundle: .module)) {
                if let page = renamingPage { save(layout.renamingPage(page, to: pageName)) }
                renamingPage = nil
            }
            Button(String(localized: "cancel", bundle: .module), role: .cancel) { renamingPage = nil }
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: editTick)
        .sensoryFeedback(.impact(weight: .light), trigger: pickUpTick)
        .sensoryFeedback(.selection, trigger: dropTick)
        .task(id: "\(timeframeRaw)-\(refreshTick)-\(areas.hashValue)") {
            await loadRangeData()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshTick += 1 }
            // Like the iPhone home screen: edit mode ends when the app goes away.
            if phase == .background, editing { stopEditing() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshTick += 1
        }
    }

    private var widgetPalette: HomeWidgetPalette {
        HomeWidgetPalette(background: theme.surface, accents: [
            .calories: .green, .protein: theme.protein, .carbs: theme.carbs, .fat: theme.fat,
            .workouts: theme.workout, .sleep: theme.sleep, .weight: theme.weight, .general: theme.accent,
        ], surfaceHex: theme.surfaceHex)
    }

    // MARK: Pages

    /// Up to three pages side by side; swipe follows the reading direction (right to
    /// left in Hebrew), with page dots below.
    private var pager: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(pages, id: \.index) { page in
                    pageView(page)
                        .containerRelativeFrame(.horizontal)
                        .id(page.index)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $currentPage)
        .scrollIndicators(.hidden)
        .scrollDisabled(draggedKind != nil)
    }

    private func pageView(_ page: ResolvedHomePage) -> some View {
        // Read here so an auto-scroll step re-reads the position binding.
        let _ = scrollTick
        return ScrollView {
            // 16pt between rows, as Home always had: the default (today's cards) draws
            // exactly like the original Home.
            VStack(spacing: 16) {
                Picker(String(localized: "timeframe", bundle: .module), selection: $timeframeRaw) {
                    Text("timeframeDay", bundle: .module).tag(DashboardTimeframe.day.rawValue)
                    Text("timeframeWeek", bundle: .module).tag(DashboardTimeframe.week.rawValue)
                }
                .pickerStyle(.segmented)

                if pages.count > 1 || editing { pageHeader(page) }

                if page.isEmpty {
                    emptyPage(page)
                    if editing { rowGap(page: page.index, row: 0) }
                } else {
                    rows(page)
                }

                if editorOn, !editing, page.index == pages[0].index { prompts(page) }

                // Without Pro: where a second page would go, its Pro entry (the
                // paywall pattern; nothing while the subscription is off).
                if editing, proFeatures.isLocked(.customHome), page.index == pages.last?.index {
                    ProLockedEntry(feature: .customHome) {
                        Label(String(localized: "homeMorePages", bundle: .module), systemImage: "rectangle.stack.badge.plus")
                            .font(.subheadline)
                    }
                    .homeWidgetContainer()
                }

                // Live cards are not part of the layout: at the bottom of the first page
                // while active, where Home always had them.
                if page.index == pages[0].index { liveBanners }
            }
            .padding()
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.6).onEnded { _ in startEditing() },
                isEnabled: editorOn && !editing
            )
        }
        .contentMargins(.bottom, bottomClearance, for: .scrollContent)
        .scrollPosition(Binding(
            get: { _ = scrollTick; return scrollTracker.positions[page.index] ?? ScrollPosition(edge: .top) },
            set: { scrollTracker.positions[page.index] = $0 }))
        .onScrollGeometryChange(for: [CGFloat].self) { geo in
            [geo.contentOffset.y, max(geo.contentSize.height + geo.contentInsets.top + geo.contentInsets.bottom
                                      - geo.containerSize.height, 0)]
        } action: { [tracker = scrollTracker] _, new in
            tracker.offsets[page.index] = new[0]
            tracker.maxOffsets[page.index] = new[1]
        }
        .overlay {
            if draggedKind != nil {
                VStack(spacing: 0) {
                    HomeAutoScrollEdge(direction: -1, onScroll: { autoScroll = $0 }, onDrop: finishDrop)
                    Spacer(minLength: 0).allowsHitTesting(false)
                    HomeAutoScrollEdge(direction: 1, onScroll: { autoScroll = $0 }, onDrop: finishDrop)
                }
            }
        }
    }

    /// While a dragged widget hovers the top or bottom strip, the page scrolls that way
    /// (about 360pt a second), stopping at either end.
    private func runAutoScroll() async {
        guard autoScroll != 0 else { return }
        let page = pages[pageIndex].index
        let tracker = scrollTracker
        while !Task.isCancelled, autoScroll != 0, draggedKind != nil {
            let now = tracker.offsets[page] ?? 0
            let target = min(max(now + CGFloat(autoScroll) * 6, 0), tracker.maxOffsets[page] ?? 0)
            guard target != now else { break }
            tracker.offsets[page] = target
            var position = tracker.positions[page] ?? ScrollPosition(edge: .top)
            position.scrollTo(y: target)
            tracker.positions[page] = position
            scrollTick &+= 1
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    /// The rows, each widget sharing its row's width. Outside edit mode widgets with
    /// nothing to show that should step aside (Health not connected, no insight) are
    /// left out and the rest of their row grows; the largest text sizes draw one widget
    /// per row.
    @ViewBuilder
    private func rows(_ page: ResolvedHomePage) -> some View {
        let shown = page.rows(hiding: editing ? [] : stepAside(page), maxPerRow: HomeWidgetMetrics.maxPerRow(dynamicTypeSize))
        let appear = HomeMotion.appear(reduceMotion: reduceMotion)
        if editing { rowGap(page: page.index, row: shown.first?.storedIndex ?? 0) }
        ForEach(Array(shown.enumerated()), id: \.element.id) { offset, row in
            if !editing, row.cards.count == 1, let card = row.cards.first, card.locked == nil, card.kind.isCombined {
                // One of today's cards outside edit mode: drawn straight into the page,
                // with nothing around it, so it lays out (and hides itself) exactly as
                // on the original Home.
                classicCard(card)
            } else {
                HStack(alignment: .top, spacing: HomeWidgetMetrics.rowSpacing) {
                    ForEach(row.cards) { card in
                        slot(card, width: row.width, page: page)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .transition(appear)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if editing {
                let next = offset + 1 < shown.count ? shown[offset + 1].storedIndex : row.storedIndex + 1
                rowGap(page: page.index, row: max(next, row.storedIndex + 1))
            }
        }
    }

    /// Widgets that leave Home while empty (`HomeCardKind.hidesWhenEmpty`).
    private func stepAside(_ page: ResolvedHomePage) -> Set<HomeCardKind> {
        Set(page.cards.filter { $0.locked == nil && $0.kind.hidesWhenEmpty && reading($0).empty != nil }.map(\.kind))
    }

    private func rowGap(page: Int, row: Int) -> some View {
        let target = HomeDropTarget.newRow(page: page, row: row)
        return HomeRowGap(
            isTargeted: targetedGap == target,
            onHover: {
                withAnimation(layoutAnimation) { targetedGap = target }
                if let kind = draggedKind { change(layout.placing(kind, on: target, homeContext)) }
            },
            onDrop: { finishDrop() },
            onExit: { if targetedGap == target { withAnimation(layoutAnimation) { targetedGap = nil } } })
    }

    private func finishDrop() {
        draggedKind = nil
        targetedGap = nil
        autoScroll = 0
        dropTick += 1
    }

    @ViewBuilder
    private var liveBanners: some View {
        if areas.workouts, workoutStore.activeSession != nil {
            activeWorkoutBanner
        }

        if areas.sleep, sleepStore.activeSleep != nil {
            activeSleepBanner
        }
    }

    /// Prompts that used to live inside the combined cards: the calorie-target
    /// suggestion and the offer to connect Apple Health. Each hides itself when it has
    /// nothing to say.
    @ViewBuilder
    private func prompts(_ page: ResolvedHomePage) -> some View {
        let kinds = Set(page.cards.map(\.kind))
        // The nutrition and Health cards carry these prompts themselves.
        if let profile = profileStore.profile, !kinds.contains(.nutrition),
           !kinds.isDisjoint(with: [.calories, .protein, .carbs, .fat]) {
            TargetSuggestionCard(
                estimate: analyticsStore.energyEstimate,
                currentTarget: Preferences().effectiveTargets(for: profile).kcal
            ) { refreshTick += 1 }
            .id(refreshTick)
        }
        if !kinds.contains(.health), !kinds.isDisjoint(with: [.steps, .activeEnergy, .heartRate]) {
            HealthConnectCard()
        }
    }

    // MARK: One widget

    @ViewBuilder
    private func slot(_ card: ResolvedHomeCard, width: HomeWidgetWidth, page: ResolvedHomePage) -> some View {
        if editing {
            let flags = HomeEditFlags(card, in: layout, homeContext)
            HomeEditableCard(
                card: card,
                canBeBig: flags.canBeBig,
                onSettings: settingsAction(card),
                canMoveUp: flags.canMoveUp,
                canMoveDown: flags.canMoveDown,
                isDragged: draggedKind == card.kind,
                onRemove: { remove(card.kind) },
                onMove: { offset in
                    change(layout.moving(card.kind, by: offset, homeContext))
                    dropTick += 1
                },
                onJoinAbove: !flags.canJoinAbove ? nil : {
                    change(layout.joiningRowAbove(card.kind, homeContext))
                    dropTick += 1
                },
                onOwnRow: !flags.canOwnRow ? nil : {
                    change(layout.inOwnRow(card.kind, homeContext))
                    dropTick += 1
                },
                onSetBig: { big in
                    change(layout.settingBig(card.kind, big))
                    dropTick += 1
                },
                pageTargets: pages.filter { $0.index != page.index }.map { ($0.index, pageTitle($0)) },
                onMoveToPage: { target in
                    change(layout.moving(card.kind, toPage: target))
                    dropTick += 1
                },
                onPickUp: {
                    draggedKind = card.kind
                    pickUpTick += 1
                },
                onDragEnd: { [kind = card.kind] in
                    // A drop already cleared it; a cancelled drag hasn't.
                    guard draggedKind == kind else { return }
                    draggedKind = nil
                    targetedGap = nil
                    autoScroll = 0
                },
                onHover: {
                    guard let dragged = draggedKind, dragged != card.kind else { return }
                    targetedGap = nil
                    change(layout.placing(dragged, on: .card(card.kind), homeContext))
                },
                onDrop: { finishDrop() }
            ) {
                cardView(card, width: width, interactive: false)
            }
        } else {
            cardView(card, width: width, interactive: true)
        }
    }

    /// Settings (Pro) for widgets that have them; locked Pro opens nothing here (the
    /// "+" menu carries the Pro entry).
    private func settingsAction(_ card: ResolvedHomeCard) -> (() -> Void)? {
        guard card.locked == nil, card.kind.hasSettings, homeContext.customHome else { return nil }
        return { settingsKind = card.kind }
    }

    @ViewBuilder
    private func cardView(_ card: ResolvedHomeCard, width: HomeWidgetWidth, interactive: Bool) -> some View {
        if let feature = card.locked {
            LockedHomeCard(kind: card.kind, feature: feature, width: width)
        } else if card.kind.isCombined || !editorOn {
            // Today's cards, drawn exactly as before (the editor off, or a card chosen
            // in the gallery). In edit mode a card with nothing to draw gets a line.
            if editing, cardFacts.drawsNothing(card.kind) {
                EmptyHomeCardPlaceholder(kind: card.kind)
            } else {
                VStack(spacing: 16) { classicCard(card) }
            }
        } else {
            widgetBody(card, width: width, interactive: interactive)
        }
    }

    // MARK: Widget content

    /// Everything the widgets read, from the stores and the loaded history.
    private func widgetInputs(now: Date? = nil) -> HomeWidgetInputs {
        let now = now ?? homeNow()
        let shown = DisplayedMacros(meals: rangeMeals)
        let targets = profileStore.profile.map(rangeTargets(profile:))
        let events = calendarStore.eventsForDate(now)
        let water = laterFeatures.showsWater(enabledByUser: waterShown) ? waterStore : nil
        let latestHeart = health.today.latestHeartRate ?? health.today.restingHeartRate
        return HomeWidgetInputs(
            now: now, isWeek: timeframe == .week, hasProfile: profileStore.profile != nil,
            kcal: Double(shown.kcal), protein: Double(shown.protein), carbs: Double(shown.carbs), fat: Double(shown.fat),
            kcalGoal: targets?.kcal ?? 0, proteinGoal: targets?.protein ?? 0,
            carbsGoal: targets?.carbs ?? 0, fatGoal: targets?.fat ?? 0,
            dailyKcal: history.macros.map { Double($0.kcal) }, dailyProtein: history.macros.map { Double($0.protein) },
            dailyCarbs: history.macros.map { Double($0.carbs) }, dailyFat: history.macros.map { Double($0.fat) },
            waterGlasses: water?.glasses, waterGoal: water?.goal ?? 0,
            dailyWater: (water?.week ?? []).map { Double($0.glasses) },
            nextWorkout: nextWorkout(now: now),
            todayDone: events.filter { $0.status == .completed }.count,
            todayPlanned: events.filter { $0.status == .planned }.count,
            fastStartedAt: fastingStore?.active?.startedAt, fastTargetMinutes: fastingStore?.active?.targetMinutes,
            sessions: rangeSessions.filter { $0.endedAt != nil }.count, dailySessions: history.sessions,
            streak: history.streak,
            sleepHours: sleepHours, dailySleep: history.sleep, sleepGoalHours: Preferences().sleepGoalHours,
            lastNightStart: history.lastNightStart, lastNightEnd: history.lastNightEnd,
            weightKg: analyticsStore.latestWeight?.kg, weightSeries: history.weights,
            healthConnected: health.isEnabled, steps: health.today.steps,
            activeKcal: health.today.activeEnergyKcal, heartRate: latestHeart,
            insight: topInsight)
    }

    private func reading(_ card: ResolvedHomeCard, now: Date? = nil) -> HomeWidgetReading {
        HomeWidgetReading.make(card.kind, widgetInputs(now: now), options: card.options)
    }

    /// One widget: the shared widget view with the app's own actions around it.
    @ViewBuilder
    private func widgetBody(_ card: ResolvedHomeCard, width: HomeWidgetWidth, interactive: Bool) -> some View {
        let shownWidth: HomeWidgetWidth = card.big ? .full : width
        switch card.kind {
        case .fasting:
            // The timer moves on by itself.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                HomeWidgetView(kind: card.kind, reading: reading(card, now: context.date), width: shownWidth, big: card.big,
                               accessoryInCorner: true) {
                    if interactive { fastingButton(compact: !card.big) }
                }
            }
            .task { await fastingStore?.load() }
        case .water:
            HomeWidgetView(kind: card.kind, reading: reading(card), width: shownWidth, big: card.big,
                           accessoryInCorner: true) {
                if interactive { waterButton(compact: !card.big) }
            }
            .task { if let waterStore, waterStore.today == nil { await waterStore.load() } }
        case .quickLog:
            HomeWidgetView(kind: card.kind, reading: reading(card), width: shownWidth, big: card.big) {
                QuickLogButtons(compact: shownWidth == .third) { showWeightSheet = true }
                    .allowsHitTesting(interactive)
            }
        default:
            let shown = reading(card)
            let view = HomeWidgetView(kind: card.kind, reading: shown, width: shownWidth, big: card.big)
            if interactive, let action = tapAction(card.kind) ?? emptyAction(card.kind, shown) {
                Button(action: action) { view }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("home.widget.\(card.kind.rawValue)")
            } else {
                view.accessibilityIdentifier("home.widget.\(card.kind.rawValue)")
            }
        }
    }

    /// Where tapping a widget goes.
    private func tapAction(_ kind: HomeCardKind) -> (() -> Void)? {
        switch kind {
        case .weightStat, .weightTrend:
            return { showWeightSheet = true }
        case .insights:
            guard let top = analyticsStore.insights.first, let router else { return nil }
            return { router.open(InsightDestination(top.kind)) }
        case .steps, .activeEnergy, .heartRate:
            guard !health.isEnabled, let router else { return nil }
            return { router.navigate(to: .settingsHealth, in: .dashboard) }
        default:
            return nil
        }
    }

    /// An empty widget's tap: the one action its message names ("רשמו ארוחה" opens a
    /// new meal), so a first-day Home is a row of next steps, not of zeros.
    private func emptyAction(_ kind: HomeCardKind, _ reading: HomeWidgetReading) -> (() -> Void)? {
        guard let empty = reading.empty, let link = HomeWidgetReading.emptyLink(kind, empty), let router else { return nil }
        return { router.open(link) }
    }

    private func waterButton(compact: Bool) -> some View {
        Button {
            Task { await waterStore?.addGlass() }
        } label: {
            Label(String(localized: "homeLogWater", bundle: .module), systemImage: "plus")
                .labelStyle(AdaptiveLabelStyle(iconOnly: compact))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 22 : 30)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(compact ? .circle : .capsule)
        .tint(.cyan)
        .disabled(!(waterStore?.canAdd ?? false))
        .accessibilityIdentifier("home.water.add")
    }

    @ViewBuilder
    private func fastingButton(compact: Bool) -> some View {
        if let fastingStore {
            Button {
                Task {
                    if fastingStore.active != nil { await fastingStore.stop() }
                    else { await fastingStore.start(preset: fastingStore.preset) }
                }
            } label: {
                Group {
                    if fastingStore.active != nil {
                        Label(String(localized: "fastingStop", bundle: .module), systemImage: "stop.fill")
                    } else {
                        Label(String(localized: "fastingStartPreset \(FastingFormat.presetLabel(fastingStore.preset))", bundle: .module),
                              systemImage: "play.fill")
                    }
                }
                .labelStyle(AdaptiveLabelStyle(iconOnly: compact))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: compact ? nil : .infinity, minHeight: compact ? 22 : 30)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(compact ? .circle : .capsule)
            .tint(.orange)
            .accessibilityIdentifier(fastingStore.active != nil ? "fasting.stop" : "fasting.start")
        }
    }

    /// The next planned workout in the coming week, from the calendar.
    private func nextWorkout(now: Date) -> WidgetEvent? {
        guard areas.workouts else { return nil }
        let cal = Calendar.wellnessGregorian
        var upcoming: [LocalDate: [ScheduledEvent]] = [:]
        for offset in 0..<8 {
            guard let day = cal.date(byAdding: .day, value: offset, to: cal.startOfDay(for: now)) else { continue }
            let workouts = calendarStore.eventsForDate(day).filter { $0.type == .workout }
            if !workouts.isEmpty { upcoming[LocalDate(day, calendar: cal)] = workouts }
        }
        return WidgetSnapshotBuilder.nextEvents(upcoming, now: now, calendar: cal).first
    }

    /// Last night's hours (day) or the week's average (week), as the sleep stat shows.
    private var sleepHours: Double? {
        let nights = (timeframe == .week ? rangeSleep : yesterdaySleep).filter { $0.endedAt != nil }
        guard !nights.isEmpty else { return nil }
        let total = nights.compactMap(\.durationInHours).reduce(0, +)
        return timeframe == .week ? total / Double(nights.count) : total
    }

    /// The top insight in words, or the "getting to know you" line.
    private var topInsight: String? {
        if let top = analyticsStore.insights.first {
            return insightText(top, exerciseName: top.subjectId.flatMap { workoutStore.exercise(byId: $0)?.name })
        }
        if let readiness = analyticsStore.insightReadiness, readiness.isLearning {
            return insightLearningText(readiness)
        }
        return nil
    }

    /// The trend lines' data and the few values the stores don't keep at hand.
    private func loadHistory() async {
        let cal = Calendar.wellnessGregorian
        let now = homeNow()
        let today = LocalDate(now, calendar: cal)
        let todayStart = cal.startOfDay(for: now)
        guard let end = cal.date(byAdding: .day, value: 1, to: todayStart),
              let weekStart = cal.date(byAdding: .day, value: -6, to: todayStart),
              let streakStart = cal.date(byAdding: .day, value: -120, to: todayStart) else { return }
        let meals = await mealStore.mealsInRange(start: weekStart, end: end)
        let sessions = await workoutStore.sessionsInRange(start: streakStart, end: end)
        let nights = await sleepStore.entriesInRange(start: weekStart.addingTimeInterval(-86_400), end: end)
        if let weightStore, weightStore.entries.isEmpty { await weightStore.load() }
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        let lastNight = HomeWidgetSeries.lastNight(nights, now: now)
        history = HomeWidgetHistory(
            macros: HomeWidgetSeries.dailyMacros(meals, today: today, calendar: cal),
            sessions: HomeWidgetSeries.dailySessions(sessions, today: today, calendar: cal),
            sleep: HomeWidgetSeries.dailySleep(nights, today: today, calendar: cal),
            streak: WidgetSnapshotBuilder.workoutStreak(sessions: sessions, today: today, calendar: cal),
            lastNightStart: lastNight?.startedAt, lastNightEnd: lastNight?.endedAt,
            weights: (weightStore?.entries ?? []).filter { $0.recordedAt >= cutoff }
                .sorted { $0.recordedAt < $1.recordedAt }.map(\.kg))
    }

    /// One of today's cards, and for big nutrition the macro rings under it.
    @ViewBuilder
    private func classicCard(_ card: ResolvedHomeCard) -> some View {
        classicContent(card)
        if card.big, card.kind == .nutrition, let profile = profileStore.profile {
            MacroRingsCard(shown: DisplayedMacros(meals: rangeMeals),
                           targets: rangeTargets(profile: profile))
        }
    }

    /// Today's cards as Home has always drawn them.
    @ViewBuilder
    private func classicContent(_ card: ResolvedHomeCard) -> some View {
        switch card.kind {
        case .nutrition:
            if let profile = profileStore.profile {
                calorieCard(profile: profile)
                TargetSuggestionCard(
                    estimate: analyticsStore.energyEstimate,
                    currentTarget: Preferences().effectiveTargets(for: profile).kcal
                ) { refreshTick += 1 }
                .id(refreshTick)
            }
        case .schedule:
            todayEventsCard
        case .waterCard:
            // Water (W3): hidden unless built in and switched on in Settings.
            WaterCard()
        case .fastingCard:
            // Intermittent fasting (Pro, F5): hidden unless the feature is on and
            // left on under Settings → What to show.
            FastingCard()
        case .quickStats:
            quickStatsRow
        case .health:
            // Apple Health: today's steps, calories and heart rate, or the offer to connect.
            HealthActivityCard(summary: health.today)
            HealthConnectCard()
        case .insightsCard:
            InsightsSection(insights: analyticsStore.insights, readiness: analyticsStore.insightReadiness)
        case .macroRings:
            if let profile = profileStore.profile {
                MacroRingsCard(shown: DisplayedMacros(meals: rangeMeals),
                               targets: rangeTargets(profile: profile))
            }
        case .workoutsStat:
            workoutsStat
        case .sleepStat:
            sleepStat
        case .weightStat:
            weightStat
        default:
            widgetBody(card, width: .full, interactive: true)
        }
    }

    // MARK: Edit controls

    /// Edit mode's only bar: "+" (add a widget, add a page, reset) and Done.
    private var editTopBar: some View {
        HStack {
            Menu {
                Button { showsGallery = true } label: {
                    Label(String(localized: "homeAddWidget", bundle: .module), systemImage: "plus.square.on.square")
                }
                .accessibilityIdentifier("home.addCard")
                if homeContext.customHome, layout.canAddPage {
                    Button {
                        let added = layout.addingPage()
                        save(added)
                        withAnimation(layoutAnimation) { currentPage = added.pages.count - 1 }
                    } label: {
                        Label(String(localized: "homeAddPage", bundle: .module), systemImage: "rectangle.stack.badge.plus")
                    }
                    .accessibilityIdentifier("home.addPage")
                }
                Divider()
                Button(role: .destructive) { confirmsReset = true } label: {
                    Label(String(localized: "homeReset", bundle: .module), systemImage: "arrow.counterclockwise")
                }
                .accessibilityIdentifier("home.reset")
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .frame(width: 36, height: 36)
                    .background(.regularMaterial, in: Circle())
            }
            .menuOrder(.fixed)
            .accessibilityLabel(Text("add", bundle: .module))
            .accessibilityIdentifier("home.editAdd")

            Spacer()

            if proFeatures.isLocked(.customHome) {
                ProLockedEntry(feature: .customHome) {
                    Text("homeProExtras", bundle: .module).font(.caption.weight(.semibold))
                }
                .fixedSize()
            }

            Button(action: stopEditing) {
                Text("homeDone", bundle: .module)
                    .font(.body.weight(.semibold))
                    .padding(.horizontal, 16)
                    .frame(height: 36)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .accessibilityIdentifier("home.done")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    /// The page's name, centered; in edit mode with pages (Pro) also rename / delete.
    private func pageHeader(_ page: ResolvedHomePage) -> some View {
        HStack(spacing: 12) {
            Text(pageTitle(page))
                .font(.title3.bold())
                .accessibilityAddTraits(.isHeader)
            if editing && homeContext.customHome {
                Button {
                    pageName = page.name ?? ""
                    renamingPage = page.index
                } label: {
                    Image(systemName: "pencil")
                }
                .accessibilityLabel(Text("homeRenamePage", bundle: .module))
                .accessibilityIdentifier("home.renamePage")
                if page.index > 0 {
                    Button(role: .destructive) {
                        if layout.pages[page.index].cards.isEmpty { deletePage(page.index) }
                        else { deletingPage = page.index }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel(Text("homeDeletePage", bundle: .module))
                    .accessibilityIdentifier("home.deletePage")
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Deletes an extra page (its widgets go back to the gallery) and shows the one
    /// before it.
    private func deletePage(_ index: Int) {
        change(layout.removingPage(index))
        dropTick += 1
        withAnimation(layoutAnimation) { currentPage = max(index - 1, 0) }
    }

    private func pageTitle(_ page: ResolvedHomePage) -> String {
        if let name = page.name { return name }
        return page.index == 0
            ? String(localized: "homePageToday", bundle: .module)
            : String(localized: "homePageNumber \(page.index + 1)", bundle: .module)
    }

    /// No widget showing: one line and the "+" (an empty Home is never just blank). A
    /// page whose widgets "What to show" hides says so; an empty extra page can be
    /// deleted right here while editing.
    private func emptyPage(_ page: ResolvedHomePage) -> some View {
        VStack(spacing: 12) {
            Text(layout.hidesEverything(onPage: page.index, homeContext) ? "homeAllHiddenHint" : "homeEmptyHint",
                 bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button { showsGallery = true } label: {
                Label(String(localized: "homeAddWidget", bundle: .module), systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("home.emptyAdd")
            if editing, page.index > 0, layout.pages[page.index].cards.isEmpty {
                Button(role: .destructive) {
                    deletePage(page.index)
                } label: {
                    Label(String(localized: "homeDeletePage", bundle: .module), systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home.deleteEmptyPage")
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    /// Room under the last row for the floating + (56pt and its 8pt margin) and the
    /// page dots, so the last widget scrolls clear of them.
    private var bottomClearance: CGFloat {
        guard editorOn else { return 0 }
        return (editing ? 0 : 72) + (pages.count > 1 ? 28 : 0)
    }

    /// The page dots, and the floating + with "Edit Home" and "Add widget".
    private var bottomControls: some View {
        VStack(spacing: 6) {
            if pages.count > 1 {
                HomePageDots(count: pages.count, current: Binding(
                    get: { pageIndex }, set: { new in withAnimation(layoutAnimation) { currentPage = new } }))
            }
            if !editing {
                FloatingAddMenu {
                    Button { startEditing() } label: {
                        Label(String(localized: "homeEdit", bundle: .module), systemImage: "square.and.pencil")
                    }
                    .accessibilityIdentifier("home.edit")
                    Button { showsGallery = true } label: {
                        Label(String(localized: "homeAddWidget", bundle: .module), systemImage: "plus.square.on.square")
                    }
                }
            }
        }
    }

    private func loadRangeData() async {
        let cal = Calendar.wellnessGregorian
        let todayStart = cal.startOfDay(for: homeNow())
        // Not `+ 86400`: a DST day is 23 or 25 hours (UI-8).
        let end = cal.date(byAdding: .day, value: 1, to: todayStart)!
        let start: Date
        if timeframe == .week {
            start = cal.date(byAdding: .day, value: -6, to: todayStart)!
        } else {
            start = todayStart
        }
        rangeMeals = await mealStore.mealsInRange(start: start, end: end)
        rangeSessions = await workoutStore.sessionsInRange(start: start, end: end)
        rangeSleep = await sleepStore.entriesInRange(start: start, end: end)
        if timeframe == .day {
            let yesterdayStart = cal.date(byAdding: .day, value: -1, to: todayStart)!
            yesterdaySleep = await sleepStore.entriesInRange(start: yesterdayStart, end: todayStart)
        }
        await refreshInsights(analytics: analyticsStore, profile: profileStore.profile, workouts: workoutStore,
                              includeDeep: proFeatures.deepInsights)
        if editorOn { await loadHistory() }
    }

    // MARK: - Nutrition Card

    /// The day's (or week's) targets, as the nutrition card computes them.
    private func rangeTargets(profile: UserProfile) -> EffectiveTargets {
        let targets = Preferences().effectiveTargets(for: profile)
        guard timeframe == .week else { return targets }
        return EffectiveTargets(kcal: targets.kcal * 7, protein: targets.protein * 7,
                                carbs: targets.carbs * 7, fat: targets.fat * 7)
    }


    @ViewBuilder
    private func calorieCard(profile: UserProfile) -> some View {
        let isWeek = timeframe == .week
        let days = 7.0
        // Same rule as the Meals tab: the sum of the rounded meal rows (UI-9), so
        // the two screens show the same day total.
        let shown = DisplayedMacros(meals: rangeMeals)
        let kcal = Double(shown.kcal)
        // Derived from the profile unless the user set an override (GAP-2).
        let targets = Preferences().effectiveTargets(for: profile)
        let kcalTarget = isWeek ? targets.kcal * days : targets.kcal
        let proteinTarget = isWeek ? targets.protein * days : targets.protein
        let carbsTarget = isWeek ? targets.carbs * days : targets.carbs
        let fatTarget = isWeek ? targets.fat * days : targets.fat

        VStack(spacing: 14) {
            Text(isWeek ? "weeklyNutrition" : "todaysNutrition", bundle: .module)
                .font(.headline)
                .frame(maxWidth: .infinity)

            // Parked for the first release (ReleaseScope): the big calorie figure
            // and its wide bar. Calories are one bar among the macros instead.
            if ReleaseScope.showsCalorieHero {
                VStack(spacing: 6) {
                    // consumed / target, the same order as the macro rows (UI-10).
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(Int(kcal))")
                            .font(.title.bold())
                        Text("/")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("\(Int(kcalTarget))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("kcal", bundle: .module)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if isWeek {
                            Text("(\(Int(kcal / days)) \(String(localized: "dailyAvg", bundle: .module)))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Capsule()
                        .fill(Color.green.opacity(0.2))
                        .frame(height: 10)
                        .overlay(alignment: .leading) {
                            GeometryReader { geo in
                                Capsule()
                                    .fill(Color.green)
                                    .frame(width: kcalTarget > 0 ? geo.size.width * min(kcal / kcalTarget, 1.0) : 0)
                            }
                        }
                }
            }

            NutritionBars(
                shown: shown,
                targets: EffectiveTargets(kcal: kcalTarget, protein: proteinTarget, carbs: carbsTarget, fat: fatTarget),
                includesCalories: !ReleaseScope.showsCalorieHero
            )
            if let empty = HomeClassicEmpty.nutrition(meals: rangeMeals.count) {
                firstDayButton(.calories, empty, systemImage: "plus", tint: .green)
            }
        }
        .padding()
        .themeSurfaceText(theme.surfaceHex)

        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Events Card

    private var todayEventsCard: some View {
        let events = calendarStore.eventsForDate(homeNow())
        let planned = events.filter { $0.status == .planned }.count
        let done = events.filter { $0.status == .completed }.count

        return VStack(spacing: 6) {
            Text("todaysSchedule", bundle: .module)
                .font(.headline)
            if let empty = HomeClassicEmpty.schedule(done: done, planned: planned) {
                firstDayButton(.todaySchedule, empty, systemImage: "calendar.badge.plus", tint: theme.workout)
            } else {
                HStack(spacing: 16) {
                    Label(String(localized: "doneCount \(done)", bundle: .module), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Label(String(localized: "plannedCount \(planned)", bundle: .module), systemImage: "circle")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .themeSurfaceText(theme.surfaceHex)

        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Quick Stats

    /// The sleep figure, or nil when there's no finished night to show.
    private var sleepAvgText: String? {
        if timeframe == .week {
            let completed = rangeSleep.filter { $0.endedAt != nil }
            guard !completed.isEmpty else { return nil }
            let total = completed.compactMap(\.durationInHours).reduce(0, +)
            return String(format: "%.1f", total / Double(completed.count))
        }
        let completed = yesterdaySleep.filter { $0.endedAt != nil }
        guard !completed.isEmpty else { return nil }
        let total = completed.compactMap(\.durationInHours).reduce(0, +)
        return String(format: "%.1f", total)
    }

    /// Sessions, sleep and body weight side by side: today's Home row.
    @ViewBuilder
    private var quickStatsRow: some View {
        if areas.workouts || areas.sleep || areas.bodyWeight {
        HStack(spacing: 12) {
            if areas.workouts { workoutsStat }
            if areas.sleep { sleepStat }
            if areas.bodyWeight { weightStat }
        }
        }
    }

    private var workoutsStat: some View {
        let finished = rangeSessions.filter { $0.endedAt != nil }.count
        let empty = HomeClassicEmpty.workouts(finished: finished)
        return firstDayLink(.workoutsStat, empty) {
            quickStatCard(
                value: empty == nil ? "\(finished)" : HomeClassicEmpty.dash,
                subtitle: empty.map { HomeWidgetCopy.emptyMessage($0, kind: .workoutsStat) }
                    ?? String(localized: "sessions", bundle: .module),
                icon: "dumbbell",
                color: theme.workout
            )
        }
    }

    private var sleepStat: some View {
        let value = sleepAvgText
        let empty = HomeClassicEmpty.sleep(value: value)
        return firstDayLink(.sleepStat, empty) {
            quickStatCard(
                value: value ?? HomeClassicEmpty.dash,
                subtitle: empty.map { HomeWidgetCopy.emptyMessage($0, kind: .sleepStat) }
                    ?? (timeframe == .week
                        ? String(localized: "avgHours", bundle: .module)
                        : String(localized: "yesterdaySleep", bundle: .module)),
                icon: "moon.zzz",
                color: theme.sleep
            )
        }
    }

    /// A classic card's first-day action: the widgets' own prompt, opening what it says.
    private func firstDayButton(_ kind: HomeCardKind, _ empty: HomeWidgetEmpty,
                                systemImage: String, tint: Color) -> some View {
        Button {
            if let link = HomeWidgetReading.emptyLink(kind, empty) { router?.open(link) }
        } label: {
            Label(HomeWidgetCopy.emptyMessage(empty, kind: kind), systemImage: systemImage)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 30)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(tint)
        .accessibilityIdentifier("home.firstDay.\(kind.rawValue)")
    }

    /// `content`, tappable to its first-day action while `empty` is set.
    @ViewBuilder
    private func firstDayLink(_ kind: HomeCardKind, _ empty: HomeWidgetEmpty?,
                              @ViewBuilder _ content: () -> some View) -> some View {
        if let empty, let link = HomeWidgetReading.emptyLink(kind, empty), let router {
            Button { router.open(link) } label: { content() }
                .buttonStyle(.plain)
                .accessibilityIdentifier("home.firstDay.\(kind.rawValue)")
        } else {
            content()
        }
    }

    /// Body weight's home (FR-C): it used to be a toolbar icon on Sleep.
    private var weightStat: some View {
        Button { showWeightSheet = true } label: {
            quickStatCard(
                value: analyticsStore.latestWeight.map { formatWeight($0.kg) } ?? "—",
                subtitle: analyticsStore.latestWeight == nil
                    ? String(localized: "analyticsLogWeight", bundle: .module)
                    : String(localized: "kg", bundle: .module),
                icon: "scalemass",
                color: theme.weight
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("analyticsLogWeight", bundle: .module))
    }

    private func quickStatCard(value: String, subtitle: String, icon: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(color)
            Text(value)
                .font(.title2.bold())
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .themeSurfaceText(theme.surfaceHex)

        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Banners

    private var activeWorkoutBanner: some View {
        NavigationLink(value: AppRoute.workoutSession(id: workoutStore.activeSession!.id)) {
            HStack {
                Image(systemName: "timer")
                    .foregroundStyle(.green)
                Text("workoutInProgress", bundle: .module)
                    .font(.subheadline.bold())
                Spacer()
                Text("resume", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .background(.green.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var activeSleepBanner: some View {
        HStack {
            Image(systemName: "moon.zzz.fill")
                .foregroundStyle(theme.sleep)
            Text("sleepTrackingActive", bundle: .module)
                .font(.subheadline.bold())
            Spacer()
            Text("sleepSince \(sleepStore.activeSleep!.startedAt.formatted(date: .omitted, time: .shortened))", bundle: .module)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding()
        .background(theme.sleep.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// The daily series behind the widgets' trend lines, loaded with the range data.
struct HomeWidgetHistory: Equatable {
    var macros: [DisplayedMacros] = []
    var sessions: [Double] = []
    var sleep: [Double] = []
    var streak = 0
    var lastNightStart: Date?
    var lastNightEnd: Date?
    var weights: [Double] = []
}

/// Identifies the widget whose settings sheet is open.
private struct HomeSettingsTarget: Identifiable {
    let kind: HomeCardKind
    var id: String { kind.rawValue }
}

/// Icon and title, or the icon alone in a narrow widget (the title stays the
/// accessibility label).
private struct AdaptiveLabelStyle: LabelStyle {
    let iconOnly: Bool

    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            HStack(spacing: 4) {
                configuration.icon
                configuration.title.lineLimit(1).minimumScaleFactor(0.8)
            }
        }
    }
}

/// The layout before a remove, for the "Undo" toast.
struct HomeUndo: Equatable {
    let id = UUID()
    let layout: HomeLayout
    let kind: HomeCardKind
}

/// Scroll state the view reads only for auto-scroll. A plain class (not observed), so
/// the per-frame writes while scrolling never redraw Home.
@MainActor
final class HomeScrollTracker {
    var positions: [Int: ScrollPosition] = [:]
    var offsets: [Int: CGFloat] = [:]
    var maxOffsets: [Int: CGFloat] = [:]
}

/// Counts Home's body evaluations, for the test that scrolling never redraws Home.
@MainActor
final class HomeBodyProbe {
    private(set) var count = 0
    @discardableResult
    func tick() -> Int { count += 1; return count }
}

extension EnvironmentValues {
    @Entry var homeBodyProbe: HomeBodyProbe? = nil
}

extension EnvironmentValues {
    /// The app's clock: what "today" is for Home's cards and widgets and the calendar's
    /// grids. The wall clock in the app; a fixed moment in tests, so a screen shows the
    /// day a dataset was written for.
    @Entry var homeNow: @Sendable () -> Date = { Date() }
}

/// The classic cards' first day (§25): a dash and one next action, in the widgets' own
/// words, instead of a zero that reads like an error. nil = show the figure.
enum HomeClassicEmpty {
    static let dash = "—"
    static func nutrition(meals: Int) -> HomeWidgetEmpty? { meals == 0 ? .nothingEaten : nil }
    static func workouts(finished: Int) -> HomeWidgetEmpty? { finished == 0 ? .noWorkouts : nil }
    static func sleep(value: String?) -> HomeWidgetEmpty? { value == nil ? .noData : nil }
    static func schedule(done: Int, planned: Int) -> HomeWidgetEmpty? { done + planned == 0 ? .nothingPlanned : nil }
}
