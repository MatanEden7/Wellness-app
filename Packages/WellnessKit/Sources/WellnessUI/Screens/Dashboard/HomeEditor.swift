import SwiftUI
import UniformTypeIdentifiers
import WellnessServices

// Custom Home edit mode (F6 H1, `docs/FEATURE_BRIEFS.md` §25): the wiggling card with
// its "−", the size menu (Pro), drag and drop, VoiceOver actions, the card gallery and
// the page dots. The layout rules live in `HomeLayout` (WellnessServices).

/// One card in edit mode. The card itself stops taking taps; "−" removes it, the
/// size menu (Pro) resizes it, drag moves it, and VoiceOver gets Move up / Move down /
/// Remove (drag alone is not accessible).
struct HomeEditableCard<Content: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let card: ResolvedHomeCard
    /// Sizes the user may pick (empty without Pro, or when the card has only one).
    let sizes: [HomeCardSize]
    let canMoveUp: Bool
    let canMoveDown: Bool
    let onRemove: () -> Void
    let onMove: (Int) -> Void
    let onResize: (HomeCardSize) -> Void
    /// Other pages this card can move to (Pro pages): index and title.
    var pageTargets: [(index: Int, title: String)] = []
    var onMoveToPage: (Int) -> Void = { _ in }
    let onPickUp: () -> Void
    /// A card id was dropped on this card: it takes this card's place.
    let onDrop: (String) -> Bool
    @ViewBuilder let content: () -> Content

    @State private var wiggle = false

    var body: some View {
        content()
            .allowsHitTesting(false)
            // The card stops taking taps; this layer takes the drag and the drop instead.
            .overlay {
                Color.clear
                    .contentShape(RoundedRectangle(cornerRadius: 12))
                    .onDrag {
                        onPickUp()
                        return NSItemProvider(object: card.id as NSString)
                    }
                    .onDrop(of: [.plainText, .utf8PlainText, .text], isTargeted: nil) { providers in
                        guard let provider = providers.first else { return false }
                        _ = provider.loadObject(ofClass: NSString.self) { item, _ in
                            guard let id = (item as? NSString).map(String.init) else { return }
                            Task { @MainActor in _ = onDrop(id) }
                        }
                        return true
                    }
            }
            .padding(.top, 6)
            .overlay(alignment: .topLeading) {
                Button(role: .destructive, action: onRemove) {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .red)
                }
                .buttonStyle(.plain)
                .offset(x: -6, y: -4)
                .accessibilityIdentifier("home.remove.\(card.id)")
            }
            .overlay(alignment: .topTrailing) {
                if sizes.count > 1 || !pageTargets.isEmpty {
                    Menu {
                        ForEach(sizes.count > 1 ? sizes : [], id: \.self) { size in
                            Button {
                                onResize(size)
                            } label: {
                                if size == card.size {
                                    Label(HomeSizeCopy.title(size), systemImage: "checkmark")
                                } else {
                                    Text(HomeSizeCopy.title(size))
                                }
                            }
                        }
                        if !pageTargets.isEmpty {
                            Divider()
                            ForEach(pageTargets, id: \.index) { target in
                                Button {
                                    onMoveToPage(target.index)
                                } label: {
                                    Label(String(localized: "homeMoveToPage \(target.title)", bundle: .module),
                                          systemImage: "arrow.right.doc.on.clipboard")
                                }
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle.fill")
                            .font(.title2)
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, .gray)
                    }
                    .buttonStyle(.plain)
                    .offset(x: 6, y: -4)
                    .accessibilityIdentifier("home.cardMenu.\(card.id)")
                }
            }
            .rotationEffect(.degrees(wiggle ? 0.9 : -0.9))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.14).repeatForever(autoreverses: true)) { wiggle = true }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(HomeCardCopy.title(card.kind)))
            .accessibilityHint(Text("homeEditCardHint", bundle: .module))
            .accessibilityIdentifier("home.card.\(card.id)")
            .accessibilityActions {
                if canMoveUp {
                    Button(String(localized: "homeMoveUp", bundle: .module)) { onMove(-1) }
                }
                if canMoveDown {
                    Button(String(localized: "homeMoveDown", bundle: .module)) { onMove(1) }
                }
                Button(String(localized: "homeRemoveCard", bundle: .module), action: onRemove)
                ForEach(sizes.filter { $0 != card.size }, id: \.self) { size in
                    Button(HomeSizeCopy.title(size)) { onResize(size) }
                }
                ForEach(pageTargets, id: \.index) { target in
                    Button(String(localized: "homeMoveToPage \(target.title)", bundle: .module)) {
                        onMoveToPage(target.index)
                    }
                }
            }
    }
}

enum HomeSizeCopy {
    static func title(_ size: HomeCardSize) -> String {
        String(localized: String.LocalizationValue(HomeCardCopy.sizeKey(size)), bundle: .module)
    }
}

/// The "+" gallery: every card that can be added to this page. Pro cards the user
/// can't open yet show their Pro badge and open the paywall.
struct HomeGallerySheet: View {
    @Environment(\.dismiss) private var dismiss
    let kinds: [HomeCardKind]
    let locked: (HomeCardKind) -> ProFeature?
    let onAdd: (HomeCardKind) -> Void

    var body: some View {
        NavigationStack {
            List {
                if kinds.isEmpty {
                    Text("homeGalleryEmpty", bundle: .module)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                }
                ForEach(kinds, id: \.self) { kind in
                    if let feature = locked(kind) {
                        ProLockedEntry(feature: feature) { label(kind) }
                    } else {
                        Button {
                            onAdd(kind)
                            dismiss()
                        } label: {
                            HStack {
                                label(kind)
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("home.gallery.\(kind.rawValue)")
                    }
                }
            }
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

    private func label(_ kind: HomeCardKind) -> some View {
        Label(HomeCardCopy.title(kind), systemImage: HomeCardCopy.icon(kind))
    }
}

/// Page dots under a multi-page Home: tap one to go there; VoiceOver adjusts.
struct HomePageDots: View {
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
                    .onTapGesture { withAnimation { current = index } }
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
