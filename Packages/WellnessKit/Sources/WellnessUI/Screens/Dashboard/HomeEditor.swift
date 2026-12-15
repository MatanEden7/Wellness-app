import SwiftUI
import UniformTypeIdentifiers
import WellnessServices
import WellnessWidgetsUI

// Custom Home edit mode (F6, `docs/FEATURE_BRIEFS.md` §25): the jiggling widget with
// its small "−", the long-press menu (big / regular, remove, settings, move to page),
// drag and drop into rows, VoiceOver actions, the widget gallery and the page dots.
// The layout rules live in `HomeLayout` (WellnessServices).

/// Every motion choice on Home in one place, so Reduce Motion can't be missed: layout
/// changes spring (a short fade with Reduce Motion), and edit mode jiggles (still,
/// with no tilt, with Reduce Motion).
enum HomeMotion {
    static func layout(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.82)
    }

    /// The tilt a jiggling widget swings to (either way), or 0: no jiggle.
    static func jiggleDegrees(height: CGFloat, reduceMotion: Bool) -> Double {
        reduceMotion ? 0 : HomeWidgetMetrics.jiggleDegrees(height: height)
    }

    /// How a widget appears and goes as rows re-pack.
    static func appear(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .scale(scale: 0.85).combined(with: .opacity)
    }

    /// How the "Removed · Undo" toast comes and goes.
    static func toast(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity)
    }
}

/// What a widget in edit mode can do now, read from the layout exactly as the
/// buttons and VoiceOver offer it.
struct HomeEditFlags: Equatable {
    var canMoveUp: Bool
    var canMoveDown: Bool
    var canJoinAbove: Bool
    var canOwnRow: Bool
    var canBeBig: Bool

    init(canMoveUp: Bool, canMoveDown: Bool, canJoinAbove: Bool, canOwnRow: Bool, canBeBig: Bool) {
        self.canMoveUp = canMoveUp; self.canMoveDown = canMoveDown
        self.canJoinAbove = canJoinAbove; self.canOwnRow = canOwnRow; self.canBeBig = canBeBig
    }

    init(_ card: ResolvedHomeCard, in layout: HomeLayout, _ context: HomeContext) {
        self.init(
            canMoveUp: layout.canMove(card.kind, by: -1, context),
            canMoveDown: layout.canMove(card.kind, by: 1, context),
            canJoinAbove: layout.joiningRowAbove(card.kind, context) != layout,
            canOwnRow: layout.inOwnRow(card.kind, context) != layout,
            canBeBig: card.locked == nil && card.kind.canBeBig)
    }
}

/// One VoiceOver action on a widget in edit mode (drag alone is not accessible).
enum HomeEditAction: Hashable {
    case moveUp, moveDown, joinRowAbove, ownRow, remove, makeBig, makeRegular, settings
    case moveToPage(index: Int, title: String)

    /// The actions offered, in the order VoiceOver lists them. Remove is always there.
    static func available(
        _ flags: HomeEditFlags, big: Bool, hasSettings: Bool, pageTargets: [(index: Int, title: String)]
    ) -> [HomeEditAction] {
        var actions: [HomeEditAction] = []
        if flags.canMoveUp { actions.append(.moveUp) }
        if flags.canMoveDown { actions.append(.moveDown) }
        if flags.canJoinAbove { actions.append(.joinRowAbove) }
        if flags.canOwnRow { actions.append(.ownRow) }
        actions.append(.remove)
        if flags.canBeBig { actions.append(big ? .makeRegular : .makeBig) }
        if hasSettings { actions.append(.settings) }
        actions += pageTargets.map { .moveToPage(index: $0.index, title: $0.title) }
        return actions
    }

    var title: String {
        switch self {
        case .moveUp: String(localized: "homeMoveUp", bundle: .module)
        case .moveDown: String(localized: "homeMoveDown", bundle: .module)
        case .joinRowAbove: String(localized: "homeJoinRowAbove", bundle: .module)
        case .ownRow: String(localized: "homeOwnRow", bundle: .module)
        case .remove: String(localized: "homeRemoveCard", bundle: .module)
        case .makeBig: String(localized: "homeWidgetBig", bundle: .module)
        case .makeRegular: String(localized: "homeWidgetRegular", bundle: .module)
        case .settings: String(localized: "homeWidgetSettings", bundle: .module)
        case .moveToPage(_, let title): String(localized: "homeMoveToPage \(title)", bundle: .module)
        }
    }
}

/// One widget in edit mode. The widget itself stops taking taps; "−" removes it, a
/// long press opens its menu, drag moves it (rows re-pack live while it hovers), and
/// VoiceOver gets Move up / Move down / Remove / Big (drag alone is not accessible).
struct HomeEditableCard<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: ResolvedHomeCard
    /// Big / regular is offered (single widgets that aren't locked).
    let canBeBig: Bool
    /// The widget's settings (Pro); nil = no settings entry.
    let onSettings: (() -> Void)?
    let canMoveUp: Bool
    let canMoveDown: Bool
    /// Being dragged: drawn faded in its live spot.
    let isDragged: Bool
    let onRemove: () -> Void
    let onMove: (Int) -> Void
    /// VoiceOver: join the row above / take a row of its own; nil = not possible now.
    var onJoinAbove: (() -> Void)?
    var onOwnRow: (() -> Void)?
    let onSetBig: (Bool) -> Void
    /// Other pages this widget can move to (Pro pages): index and title.
    var pageTargets: [(index: Int, title: String)] = []
    var onMoveToPage: (Int) -> Void = { _ in }
    let onPickUp: () -> Void
    /// The drag is over however it ended — dropped, or let go outside any target
    /// (SwiftUI reports no cancel, so this comes from the drag item going away).
    var onDragEnd: @MainActor @Sendable () -> Void = {}
    /// Something is dragged over this widget / dropped on it.
    let onHover: () -> Void
    let onDrop: () -> Void
    @ViewBuilder let content: () -> Content

    @State private var wiggle = false
    /// The tile's height, for a jiggle that stays small on tall cards.
    @State private var height: CGFloat = 0

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: HomeWidgetMetrics.cornerRadius, style: .continuous)
    }

    var body: some View {
        content()
            .allowsHitTesting(false)
            // The widget stops taking taps; this layer takes the long press, the drag
            // and the drop instead.
            .overlay {
                shape.fill(Color.clear)
                    .contentShape(.dragPreview, shape)
                    .contentShape(shape)
                    .contextMenu { menu }
                    .onDrag {
                        onPickUp()
                        let item = HomeDragItem(object: card.id as NSString)
                        item.onEnd = onDragEnd
                        return item
                    }
                    .onDrop(of: [.plainText, .utf8PlainText, .text],
                            delegate: HomeDropDelegate(onHover: onHover, onDrop: onDrop))
            }
            .opacity(isDragged ? 0.35 : 1)
            .overlay(alignment: .topLeading) {
                Button(role: .destructive, action: onRemove) {
                    // A fixed size: the badge never grows over the content with the text.
                    Image(systemName: "minus")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(.primary)
                        .frame(width: HomeWidgetMetrics.removeBadgeSize, height: HomeWidgetMetrics.removeBadgeSize)
                        .background(.regularMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.08)))
                        .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                // Centered on the corner (negative padding follows the reading
                // direction: the right corner in Hebrew).
                .padding(.leading, -HomeWidgetMetrics.removeBadgeReach)
                .padding(.top, -HomeWidgetMetrics.removeBadgeReach)
                .accessibilityLabel(Text("homeRemoveCard", bundle: .module))
                .accessibilityIdentifier("home.remove.\(card.id)")
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
            // Reduce Motion: no jiggle, and no tilt either.
            .rotationEffect(.degrees((wiggle ? 1 : -1) * HomeMotion.jiggleDegrees(height: height, reduceMotion: reduceMotion)))
            .onAppear {
                guard !reduceMotion else { return }
                // Widgets start their jiggle a little apart, like the iPhone home screen.
                let delay = Double(card.id.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 7) * 0.02
                withAnimation(.easeInOut(duration: 0.13).repeatForever(autoreverses: true).delay(delay)) {
                    wiggle = true
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(HomeCardCopy.title(card.kind)))
            // Size only where it can change (a full-width card is just its title).
            .accessibilityValue(canBeBig ? Text(card.big ? "homeWidgetBig" : "homeWidgetRegular", bundle: .module) : Text(verbatim: ""))
            .accessibilityHint(Text("homeEditCardHint", bundle: .module))
            .accessibilityIdentifier("home.card.\(card.id)")
            .accessibilityActions {
                ForEach(actions, id: \.self) { action in
                    Button(action.title) { perform(action) }
                }
            }
    }

    private var actions: [HomeEditAction] {
        HomeEditAction.available(
            HomeEditFlags(canMoveUp: canMoveUp, canMoveDown: canMoveDown, canJoinAbove: onJoinAbove != nil,
                          canOwnRow: onOwnRow != nil, canBeBig: canBeBig),
            big: card.big, hasSettings: onSettings != nil, pageTargets: pageTargets)
    }

    private func perform(_ action: HomeEditAction) {
        switch action {
        case .moveUp: onMove(-1)
        case .moveDown: onMove(1)
        case .joinRowAbove: onJoinAbove?()
        case .ownRow: onOwnRow?()
        case .remove: onRemove()
        case .makeBig: onSetBig(true)
        case .makeRegular: onSetBig(false)
        case .settings: onSettings?()
        case .moveToPage(let index, _): onMoveToPage(index)
        }
    }

    @ViewBuilder
    private var menu: some View {
        if canBeBig {
            Picker(selection: Binding(get: { card.big }, set: onSetBig)) {
                Label(String(localized: "homeWidgetRegular", bundle: .module), systemImage: "rectangle.split.2x1")
                    .tag(false)
                Label(String(localized: "homeWidgetBig", bundle: .module), systemImage: "rectangle")
                    .tag(true)
            } label: {
                Text("homeWidgetSize", bundle: .module)
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("home.size.\(card.id)")
        }
        if let onSettings {
            Button(action: onSettings) {
                Label(String(localized: "homeWidgetSettings", bundle: .module), systemImage: "slider.horizontal.3")
            }
            .accessibilityIdentifier("home.settings.\(card.id)")
        }
        ForEach(pageTargets, id: \.index) { target in
            Button {
                onMoveToPage(target.index)
            } label: {
                Label(String(localized: "homeMoveToPage \(target.title)", bundle: .module),
                      systemImage: "arrow.right.doc.on.clipboard")
            }
        }
        Divider()
        Button(role: .destructive, action: onRemove) {
            Label(String(localized: "homeRemoveCard", bundle: .module), systemImage: "minus.circle")
        }
    }
}

/// The dragged widget's item. The system lets go of it when the drag session ends,
/// dropped or cancelled, which is the only end-of-drag signal SwiftUI gives: its
/// `deinit` un-fades the widget after a drag let go outside any drop target.
final class HomeDragItem: NSItemProvider, @unchecked Sendable {
    var onEnd: (@MainActor @Sendable () -> Void)?

    deinit {
        guard let onEnd else { return }
        Task { @MainActor in onEnd() }
    }
}

/// Hover and drop for a widget: hovering re-packs the rows at once (the live preview
/// of the new widths), dropping keeps it.
struct HomeDropDelegate: DropDelegate {
    let onHover: () -> Void
    let onDrop: () -> Void
    var onExit: () -> Void = {}

    func dropEntered(info: DropInfo) { onHover() }
    func dropExited(info: DropInfo) { onExit() }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool {
        onDrop()
        return true
    }
}

/// The thin space between rows while editing: hovering a widget over it opens a new
/// row there.
struct HomeRowGap: View {
    let isTargeted: Bool
    let onHover: () -> Void
    let onDrop: () -> Void
    let onExit: () -> Void

    var body: some View {
        RoundedRectangle(cornerRadius: HomeWidgetMetrics.cornerRadius, style: .continuous)
            .fill(Color.accentColor.opacity(isTargeted ? 0.15 : 0))
            .frame(height: isTargeted ? 48 : 14)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onDrop(of: [.plainText, .utf8PlainText, .text],
                    delegate: HomeDropDelegate(onHover: onHover, onDrop: onDrop, onExit: onExit))
            .accessibilityHidden(true)
    }
}

/// The strip at the top or bottom of a page while a widget is dragged: hovering it
/// scrolls the page that way (the long Home doesn't fit the screen).
struct HomeAutoScrollEdge: View {
    /// -1 = up, 1 = down.
    let direction: Int
    let onScroll: (Int) -> Void
    let onDrop: () -> Void

    var body: some View {
        Color.clear
            .frame(height: 56)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onDrop(of: [.plainText, .utf8PlainText, .text], delegate: HomeDropDelegate(
                onHover: { onScroll(direction) }, onDrop: onDrop, onExit: { onScroll(0) }))
            .accessibilityHidden(true)
    }
}

/// "Removed · Undo" after a widget is removed in edit mode; it goes by itself after a
/// few seconds.
struct HomeUndoToast: View {
    let title: String
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(String(localized: "homeRemovedWidget \(title)", bundle: .module))
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Button(action: onUndo) {
                Text("homeUndo", bundle: .module).font(.subheadline.weight(.semibold))
            }
            .accessibilityIdentifier("home.undo")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("homeUndo", bundle: .module), onUndo)
    }
}

/// A widget's settings (Pro, `ProFeatures.customHome`).
/// A widget's own settings (Pro): live preview on top, each switch with a plain line
/// saying what it does, and "back to default". Changes apply as they're made.
struct HomeWidgetSettingsSheet<Preview: View>: View {
    @Environment(\.dismiss) private var dismiss
    let kind: HomeCardKind
    @State var options: HomeWidgetOptions
    let onChange: (HomeWidgetOptions) -> Void
    /// The widget as it will look with these settings.
    @ViewBuilder let preview: (HomeWidgetOptions) -> Preview

    private func set(_ new: HomeWidgetOptions) {
        withAnimation(.easeInOut(duration: 0.2)) { options = new }
        onChange(new)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview(options)
                        .allowsHitTesting(false)
                        .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16))
                        .listRowBackground(Color.clear)
                        .accessibilityIdentifier("home.settings.preview")
                } header: {
                    Text("homeWidgetPreview", bundle: .module)
                }
                if kind.supportsRemaining {
                    Section {
                        Toggle(isOn: Binding(get: { options.showsRemaining },
                                             set: { var o = options; o.showsRemaining = $0; set(o) })) {
                            Text("homeWidgetShowsRemaining", bundle: .module)
                        }
                        .accessibilityIdentifier("home.settings.remaining")
                    } footer: {
                        Text("homeWidgetShowsRemainingFooter", bundle: .module)
                    }
                }
                if kind.supportsTrend {
                    Section {
                        Toggle(isOn: Binding(get: { !options.hidesTrend },
                                             set: { var o = options; o.hidesTrend = !$0; set(o) })) {
                            Text("homeWidgetShowsTrend", bundle: .module)
                        }
                        .accessibilityIdentifier("home.settings.trend")
                    } footer: {
                        Text("homeWidgetShowsTrendFooter", bundle: .module)
                    }
                }
                Section {
                    Button(String(localized: "homeWidgetResetSettings", bundle: .module)) { set(.standard) }
                        .disabled(options == .standard)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("home.settings.reset")
                }
            }
            .navigationTitle(Text(HomeCardCopy.title(kind)))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "homeDone", bundle: .module)) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// The "+" gallery: every widget that can be added to this page, drawn as it will
/// look (half width), two to a row. Tap adds it; Pro widgets the user can't open yet
/// show their Pro badge and open the paywall.
struct HomeGallerySheet<Preview: View>: View {
    @Environment(\.dismiss) private var dismiss
    let kinds: [HomeCardKind]
    /// Kinds already on a page Home shows: listed with an "On Home" badge, not addable.
    var placed: Set<HomeCardKind> = []
    let locked: (HomeCardKind) -> ProFeature?
    let onAdd: (HomeCardKind) -> Void
    @ViewBuilder let preview: (HomeCardKind) -> Preview

    @State private var query = ""

    private var shown: [HomeCardKind] { Self.shown(kinds, placed: placed, query: query) }

    /// The kinds matching `query` (their title, in the app's language; blank matches
    /// all), addable ones first, each group in `kinds` order.
    nonisolated static func shown(_ kinds: [HomeCardKind], placed: Set<HomeCardKind>, query: String) -> [HomeCardKind] {
        let q = query.trimmingCharacters(in: .whitespaces)
        let matching = q.isEmpty ? kinds : kinds.filter { HomeCardCopy.title($0).localizedCaseInsensitiveContains(q) }
        return matching.filter { !placed.contains($0) } + matching.filter { placed.contains($0) }
    }

    private let columns = [GridItem(.flexible(), spacing: 12, alignment: .top),
                           GridItem(.flexible(), spacing: 12, alignment: .top)]

    private func sectionTitle(_ key: LocalizedStringKey) -> some View {
        Text(key, bundle: .module)
            .font(.headline)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func entry(_ kind: HomeCardKind) -> some View {
        if let feature = locked(kind) {
            ProLockedEntry(feature: feature) {
                Label(HomeCardCopy.title(kind), systemImage: HomeCardCopy.icon(kind))
                    .font(.subheadline)
            }
            .frame(minHeight: HomeWidgetMetrics.regularHeight - 28)
            .homeWidgetContainer(width: .half)
        } else if placed.contains(kind) {
            // Already on Home: shown as it looks, dimmed, with a badge.
            preview(kind)
                .allowsHitTesting(false)
                .opacity(0.45)
                .overlay(alignment: .topTrailing) {
                    Label(String(localized: "homeOnHome", bundle: .module), systemImage: "checkmark.circle.fill")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.regularMaterial, in: Capsule())
                        .padding(6)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(HomeCardCopy.title(kind)))
                .accessibilityValue(Text("homeOnHome", bundle: .module))
                .accessibilityIdentifier("home.gallery.placed.\(kind.rawValue)")
        } else {
            Button {
                onAdd(kind)
                dismiss()
            } label: {
                preview(kind)
                    .allowsHitTesting(false)
                    .overlay(alignment: .topTrailing) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .green)
                            .padding(6)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(HomeCardCopy.title(kind)))
            .accessibilityHint(Text("homeGalleryAddHint", bundle: .module))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("home.gallery.\(kind.rawValue)")
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if shown.isEmpty {
                    Text("homeGalleryEmpty", bundle: .module)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                }
                let cards = shown.filter(\.isCombined)
                let widgets = shown.filter { !$0.isCombined }
                VStack(alignment: .leading, spacing: 12) {
                    if !cards.isEmpty {
                        sectionTitle("homeGalleryCards")
                        // Today's Home cards, full width as they will look.
                        ForEach(cards, id: \.self) { kind in entry(kind) }
                    }
                    if !widgets.isEmpty {
                        sectionTitle("homeGalleryWidgets").padding(.top, cards.isEmpty ? 0 : 8)
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(widgets, id: \.self) { kind in entry(kind) }
                        }
                    }
                }
                .padding()
            }
            .searchable(text: $query, prompt: Text("homeGallerySearch", bundle: .module))
            .navigationTitle(Text("homeGalleryTitle", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "close", bundle: .module)) { dismiss() }
                }
            }
        }
    }
}

/// Page dots under a multi-page Home: tap one to go there; VoiceOver adjusts.
struct HomePageDots: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let count: Int
    @Binding var current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Color.primary : Color.secondary.opacity(0.4))
                    .frame(width: 7, height: 7)
                    .padding(4)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(HomeMotion.layout(reduceMotion: reduceMotion)) { current = index } }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        .background(.ultraThinMaterial, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("homePages", bundle: .module))
        .accessibilityValue(Text("homePageOf \(current + 1) \(count)", bundle: .module))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: current = min(current + 1, count - 1)
            case .decrement: current = max(current - 1, 0)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("home.pageDots")
    }
}
