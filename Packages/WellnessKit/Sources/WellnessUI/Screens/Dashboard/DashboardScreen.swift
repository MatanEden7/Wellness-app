import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

private enum DashboardTimeframe: String {
    case day, week
}

public struct DashboardScreen: View {
    @Environment(\.wellnessTheme) private var theme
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
    /// The stored layout (JSON); empty = today's Home.
    @AppStorage(Preferences.homeLayoutKey) private var layoutText = ""
    /// Tests: a layout that never touches the stored one.
    @State private var previewLayout: HomeLayout?
    @State private var editing = false
    @State private var currentPage: Int? = 0
    @State private var showsGallery = false
    @State private var confirmsReset = false
    @State private var renamingPage: Int?
    @State private var pageName = ""
    // Haptics: entering edit mode, picking a card up, dropping it.
    @State private var editTick = 0
    @State private var pickUpTick = 0
    @State private var dropTick = 0

    /// Tests and previews: Home with `layout` (never stored), optionally in edit mode.
    init(previewLayout: HomeLayout?, editing: Bool = false, page: Int = 0) {
        _previewLayout = State(initialValue: previewLayout)
        _editing = State(initialValue: editing)
        _currentPage = State(initialValue: page)
    }

    /// The editor is built in (`ReleaseScope.showsHomeEditor`). Off: today's fixed Home.
    private var editorOn: Bool { laterFeatures.homeEditor }

    private var layout: HomeLayout {
        guard editorOn else { return .standard }
        return previewLayout ?? HomeLayout.decoded(layoutText)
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
        if previewLayout != nil { previewLayout = new; return }
        layoutText = new.isStandard ? "" : new.encoded()
    }

    private func startEditing() {
        guard editorOn, !editing else { return }
        editTick += 1
        withAnimation { editing = true }
    }

    public var body: some View {
        Group {
            if pages.count > 1 {
                pager
            } else {
                pageView(pages[0])
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if editorOn { bottomControls }
        }
        .sheet(isPresented: $showWeightSheet) {
            BodyWeightSheet { refreshTick += 1 }
        }
        .sheet(isPresented: $showsGallery) {
            HomeGallerySheet(
                kinds: layout.gallery(homeContext),
                locked: { kind in
                    if case .locked(let feature) = homeContext.availability(kind) { return feature }
                    return nil
                },
                onAdd: { kind in
                    save(layout.adding(kind, toPage: pages[pageIndex].index))
                    dropTick += 1
                })
        }
        .confirmationDialog(Text("homeResetTitle", bundle: .module), isPresented: $confirmsReset, titleVisibility: .visible) {
            Button(String(localized: "homeResetConfirm", bundle: .module), role: .destructive) {
                save(.standard)
                currentPage = 0
            }
        } message: {
            Text("homeResetMessage", bundle: .module)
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
            if phase == .background { editing = false }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            refreshTick += 1
        }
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
    }

    private func pageView(_ page: ResolvedHomePage) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker(String(localized: "timeframe", bundle: .module), selection: $timeframeRaw) {
                    Text("timeframeDay", bundle: .module).tag(DashboardTimeframe.day.rawValue)
                    Text("timeframeWeek", bundle: .module).tag(DashboardTimeframe.week.rawValue)
                }
                .pickerStyle(.segmented)

                if editing { editBar }

                // Live cards are not part of the layout: with the editor on they sit on
                // top of the first page while active (before it, at the bottom).
                if editorOn, page.index == pages[0].index { liveBanners }

                if pages.count > 1 || editing { pageHeader(page) }

                if page.isEmpty {
                    emptyPage
                } else {
                    ForEach(page.rows(collapseSmall: dynamicTypeSize.isAccessibilitySize)) { row in
                        rowView(row, page: page)
                    }
                }

                if !editorOn { liveBanners }
            }
            .padding()
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.6).onEnded { _ in startEditing() },
                isEnabled: editorOn && !editing
            )
        }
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

    @ViewBuilder
    private func rowView(_ row: HomeRow, page: ResolvedHomePage) -> some View {
        switch row {
        case .full(let card):
            cardSlot(card, page: page)
        case .pair(let first, let second):
            // Laid out in reading order: the first card is on the right in Hebrew.
            HStack(alignment: .top, spacing: 12) {
                cardSlot(first, page: page).frame(maxWidth: .infinity, maxHeight: .infinity)
                if let second {
                    cardSlot(second, page: page).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func cardSlot(_ card: ResolvedHomeCard, page: ResolvedHomePage) -> some View {
        if editing {
            HomeEditableCard(
                card: card,
                sizes: homeContext.customHome && card.locked == nil ? card.kind.supportedSizes.sortedBySize : [],
                canMoveUp: layout.canMove(card.kind, by: -1, homeContext),
                canMoveDown: layout.canMove(card.kind, by: 1, homeContext),
                onRemove: {
                    withAnimation { save(layout.removing(card.kind)) }
                },
                onMove: { offset in
                    withAnimation { save(layout.moving(card.kind, by: offset, homeContext)) }
                    dropTick += 1
                },
                onResize: { size in
                    withAnimation { save(layout.resizing(card.kind, to: size)) }
                },
                pageTargets: pages.filter { $0.index != page.index }.map { ($0.index, pageTitle($0)) },
                onMoveToPage: { target in
                    withAnimation { save(layout.moving(card.kind, toPage: target)) }
                    dropTick += 1
                },
                onPickUp: { pickUpTick += 1 },
                onDrop: { id in
                    guard let dragged = HomeCardKind(rawValue: id), dragged != card.kind,
                          let target = page.cards.firstIndex(of: card) else { return false }
                    withAnimation { save(layout.moving(dragged, toVisibleIndex: target, homeContext)) }
                    dropTick += 1
                    return true
                }
            ) {
                VStack(spacing: 16) {
                    if card.locked == nil, cardFacts.drawsNothing(card.kind) {
                        EmptyHomeCardPlaceholder(kind: card.kind)
                    } else {
                        cardContent(card)
                    }
                }
                    // Never an empty box: cards whose switch is off are filtered out by
                    // the layout; the rest that draw nothing get a placeholder above.
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4]))
                    }
            }
        } else {
            cardContent(card)
        }
    }

    /// One card as Home draws it. Today's cards are drawn exactly as before.
    @ViewBuilder
    private func cardContent(_ card: ResolvedHomeCard) -> some View {
        if let feature = card.locked {
            LockedHomeCard(kind: card.kind, feature: feature)
        } else {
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
            case .water:
                // Water (W3): hidden unless built in and switched on in Settings.
                WaterCard()
            case .fasting:
                // Intermittent fasting (Pro, F5): hidden unless the feature is on and
                // left on under Settings → What to show.
                FastingCard()
            case .quickStats:
                quickStatsRow
            case .health:
                // Apple Health: today's steps, calories and heart rate, or the offer to connect.
                HealthActivityCard(summary: health.today)
                HealthConnectCard()
            case .insights:
                InsightsSection(insights: analyticsStore.insights, readiness: analyticsStore.insightReadiness)
            case .workoutsStat:
                workoutsStat
            case .sleepStat:
                sleepStat
            case .weightStat:
                weightStat
            case .macroRings:
                if let profile = profileStore.profile {
                    MacroRingsCard(shown: DisplayedMacros(meals: rangeMeals),
                                   targets: rangeTargets(profile: profile), size: card.size)
                }
            case .nextWorkout:
                NextWorkoutCard(size: card.size)
            case .streak:
                StreakCard(size: card.size)
            case .lastNightSleep:
                LastNightSleepCard(size: card.size)
            case .weightTrend:
                WeightTrendCard(size: card.size) { showWeightSheet = true }
            case .steps:
                StepsCard(size: card.size)
            case .quickLog:
                QuickLogCard { showWeightSheet = true }
            }
        }
    }

    // MARK: Edit controls

    /// Reset · Add card · Done, centered (single actions: docs/UI_ALIGNMENT.md).
    private var editBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Button(role: .destructive) { confirmsReset = true } label: {
                    Text("homeReset", bundle: .module)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home.reset")
                Button { showsGallery = true } label: {
                    Label(String(localized: "homeAddCard", bundle: .module), systemImage: "plus")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home.addCard")
                Button {
                    dropTick += 1
                    withAnimation { editing = false }
                } label: {
                    Text("homeDone", bundle: .module).bold()
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("home.done")
            }
            if homeContext.customHome, layout.canAddPage {
                Button {
                    let added = layout.addingPage()
                    save(added)
                    withAnimation { currentPage = added.pages.count - 1 }
                } label: {
                    Label(String(localized: "homeAddPage", bundle: .module), systemImage: "rectangle.stack.badge.plus")
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("home.addPage")
            } else if proFeatures.isLocked(.customHome) {
                ProLockedEntry(feature: .customHome) {
                    Label(String(localized: "homeProExtras", bundle: .module), systemImage: "square.grid.2x2")
                }
                .fixedSize()
            }
        }
        .frame(maxWidth: .infinity)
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
                        save(layout.removingPage(page.index))
                        withAnimation { currentPage = page.index - 1 }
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

    private func pageTitle(_ page: ResolvedHomePage) -> String {
        if let name = page.name { return name }
        return page.index == 0
            ? String(localized: "homePageToday", bundle: .module)
            : String(localized: "homePageNumber \(page.index + 1)", bundle: .module)
    }

    /// No card left: one line and the "+" (an empty Home is never just blank).
    private var emptyPage: some View {
        VStack(spacing: 12) {
            Text("homeEmptyHint", bundle: .module)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button { showsGallery = true } label: {
                Label(String(localized: "homeAddCard", bundle: .module), systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("home.emptyAdd")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    /// The page dots, and the floating + with "Edit Home" and "Add card".
    private var bottomControls: some View {
        VStack(spacing: 6) {
            if pages.count > 1 {
                HomePageDots(count: pages.count, current: Binding(
                    get: { pageIndex }, set: { new in withAnimation { currentPage = new } }))
            }
            if !editing {
                FloatingAddMenu {
                    Button { startEditing() } label: {
                        Label(String(localized: "homeEdit", bundle: .module), systemImage: "square.and.pencil")
                    }
                    .accessibilityIdentifier("home.edit")
                    Button { showsGallery = true } label: {
                        Label(String(localized: "homeAddCard", bundle: .module), systemImage: "plus.square.on.square")
                    }
                }
            }
        }
    }

    private func loadRangeData() async {
        let cal = Calendar.wellnessGregorian
        let todayStart = cal.startOfDay(for: Date())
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
        }
        .padding()
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Events Card

    private var todayEventsCard: some View {
        let events = calendarStore.eventsForDate(Date())
        let planned = events.filter { $0.status == .planned }.count
        let done = events.filter { $0.status == .completed }.count

        return VStack(spacing: 6) {
            Text("todaysSchedule", bundle: .module)
                .font(.headline)
            HStack(spacing: 16) {
                Label(String(localized: "doneCount \(done)", bundle: .module), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                Label(String(localized: "plannedCount \(planned)", bundle: .module), systemImage: "circle")
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Quick Stats

    private var workoutCountText: String {
        "\(rangeSessions.filter { $0.endedAt != nil }.count)"
    }

    private var sleepAvgText: String {
        if timeframe == .week {
            let completed = rangeSleep.filter { $0.endedAt != nil }
            guard !completed.isEmpty else { return "--" }
            let total = completed.compactMap(\.durationInHours).reduce(0, +)
            return String(format: "%.1f", total / Double(completed.count))
        }
        let completed = yesterdaySleep.filter { $0.endedAt != nil }
        guard !completed.isEmpty else { return "--" }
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
        quickStatCard(
            value: workoutCountText,
            subtitle: String(localized: "sessions", bundle: .module),
            icon: "dumbbell",
            color: theme.workout
        )
    }

    private var sleepStat: some View {
        quickStatCard(
            value: sleepAvgText,
            subtitle: timeframe == .week
                ? String(localized: "avgHours", bundle: .module)
                : String(localized: "yesterdaySleep", bundle: .module),
            icon: "moon.zzz",
            color: theme.sleep
        )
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

private extension Array where Element == HomeCardSize {
    /// Small, medium, large: the order the size menu lists them in.
    var sortedBySize: [HomeCardSize] {
        sorted { HomeCardSize.allCases.firstIndex(of: $0)! < HomeCardSize.allCases.firstIndex(of: $1)! }
    }
}
