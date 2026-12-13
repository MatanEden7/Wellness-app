import Charts
import PhotosUI
import SwiftUI
import WellnessDomain
import WellnessModels
import WellnessServices
import WellnessStores

// Body measurements + progress photos (Pro, `ReleaseScope.proMeasurements`, F5):
// the Analytics trend card, the list of entries and the editor. Photos stay on the
// device (`ProgressPhotoStore`).

enum MeasurementFormat {
    static func site(_ site: BodyMeasurementSite) -> String {
        switch site {
        case .waist: String(localized: "measurementSiteWaist", bundle: .module)
        case .chest: String(localized: "measurementSiteChest", bundle: .module)
        case .hips: String(localized: "measurementSiteHips", bundle: .module)
        case .arm: String(localized: "measurementSiteArm", bundle: .module)
        case .thigh: String(localized: "measurementSiteThigh", bundle: .module)
        }
    }

    static func cm(_ value: Double) -> String {
        String(localized: "measurementCm \(formatWeight(value))", bundle: .module)
    }

    static func signedCm(_ value: Double) -> String {
        let sign = value > 0 ? "+" : (value < 0 ? "−" : "")
        return sign + cm(abs(value))
    }

    /// "Waist 80 cm · Chest 95 cm" for a list row.
    static func summary(_ entry: BodyMeasurementEntry) -> String {
        BodyMeasurementSite.allCases.compactMap { s in
            entry.value(s).map { "\(site(s)) \(cm($0))" }
        }.joined(separator: " · ")
    }
}

/// Analytics card: one site's trend (picker for the site), latest and change, and
/// the way in to add a measurement or see them all. Under the body-weight area.
struct BodyMeasurementsChartSection: View {
    @Environment(\.wellnessTheme) private var theme
    @Environment(MeasurementFeatureStore.self) private var measurementStore: MeasurementFeatureStore?
    @State private var site: BodyMeasurementSite?
    @State private var showEditor = false

    var body: some View {
        if let store = measurementStore {
            content(store)
                .task { await store.load() }
                .sheet(isPresented: $showEditor) {
                    MeasurementEditorSheet(entry: nil)
                }
        }
    }

    private func content(_ store: MeasurementFeatureStore) -> some View {
        let shown = site ?? BodyMeasurementTrend.defaultSite(store.entries)
        let trend = BodyMeasurementTrend.build(store.entries, site: shown)
        return ChartCard(title: "measurementsTitle", icon: "ruler") {
            Picker(String(localized: "measurementSite", bundle: .module), selection: Binding(
                get: { shown }, set: { site = $0 })) {
                ForEach(BodyMeasurementSite.allCases, id: \.self) { s in
                    Text(MeasurementFormat.site(s)).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("measurements.site")

            if trend.points.isEmpty {
                Text("measurementsEmpty", bundle: .module)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                let dateLabel = String(localized: "date", bundle: .module)
                let cmLabel = String(localized: "measurementCmUnit", bundle: .module)
                Chart(trend.points) { p in
                    LineMark(x: .value(dateLabel, p.date), y: .value(cmLabel, p.cm))
                        .foregroundStyle(theme.weight)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value(dateLabel, p.date), y: .value(cmLabel, p.cm))
                        .foregroundStyle(theme.weight)
                        .symbolSize(30)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .chartYAxisLabel(cmLabel)
                .frame(height: 180)
                .accessibilityLabel(Text(MeasurementFormat.site(shown)))
                .accessibilityValue(chartSummary(
                    trend.points.count, trend.latest.map { formatWeight($0.cm) } ?? "—"))

                HStack(spacing: 16) {
                    MacroStat(label: "analyticsLatest",
                              value: trend.latest.map { MeasurementFormat.cm($0.cm) } ?? "—",
                              color: theme.weight)
                    // A change in cm is information, not a verdict: neutral colour.
                    MacroStat(label: "analyticsChange",
                              value: trend.changeCm.map(MeasurementFormat.signedCm) ?? "—",
                              color: .secondary)
                }
                .frame(maxWidth: .infinity)
            }

            HStack {
                Button { showEditor = true } label: {
                    Label(String(localized: "measurementsAdd", bundle: .module), systemImage: "plus.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("measurements.add")
                NavigationLink {
                    MeasurementsScreen()
                } label: {
                    Text("measurementsAll", bundle: .module).frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("measurements.all")
            }
        }
    }
}

/// Every measurement, newest first: tap to edit, swipe to delete, + to add.
struct MeasurementsScreen: View {
    @Environment(MeasurementFeatureStore.self) private var measurementStore: MeasurementFeatureStore?
    @State private var editing: BodyMeasurementEntry?
    @State private var showNew = false

    var body: some View {
        if let store = measurementStore {
            List {
                if store.entries.isEmpty {
                    Text("measurementsEmpty", bundle: .module).foregroundStyle(.secondary)
                } else {
                    ForEach(store.entries.reversed()) { entry in
                        Button { editing = entry } label: { row(entry, store: store) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let newestFirst = Array(store.entries.reversed())
                        let ids = offsets.map { newestFirst[$0].id }
                        Task { for id in ids { await store.delete(id: id) } }
                    }
                }
                Section {
                } footer: {
                    Text("measurementPhotosPrivacy", bundle: .module)
                }
            }
            .navigationTitle(Text("measurementsTitle", bundle: .module))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNew = true } label: {
                        Label(String(localized: "measurementsAdd", bundle: .module), systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showNew) { MeasurementEditorSheet(entry: nil) }
            .sheet(item: $editing) { MeasurementEditorSheet(entry: $0) }
            .task { await store.load() }
            .alert(Text("somethingWentWrong", bundle: .module),
                   isPresented: Binding(get: { store.didFail }, set: { if !$0 { store.didFail = false } })) {
                Button { } label: { Text("ok", bundle: .module) }
            } message: {
                Text("loadFailed", bundle: .module)
            }
        }
    }

    private func row(_ entry: BodyMeasurementEntry, store: MeasurementFeatureStore) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.recordedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.subheadline.weight(.semibold))
                let summary = MeasurementFormat.summary(entry)
                if !summary.isEmpty {
                    Text(summary).font(.caption).foregroundStyle(.secondary)
                }
                if let note = entry.note {
                    Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if let first = entry.photoIds.first {
                ProgressPhotoThumbnail(id: first, photos: store.photos, size: 44)
            }
        }
        .contentShape(Rectangle())
    }
}

/// One stored photo, or a placeholder when its file is on another device.
struct ProgressPhotoThumbnail: View {
    let id: String
    let photos: ProgressPhotoStore
    var size: CGFloat = 72
    @State private var image: CGImage?
    @State private var loaded = false

    var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: loaded ? "iphone.slash" : "photo")
                        .foregroundStyle(.secondary)
                }
                .accessibilityLabel(Text(loaded ? "measurementPhotoMissing" : "measurementPhotos", bundle: .module))
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .task(id: id) {
            let photos = photos, id = id, px = Int(size * 3)
            image = await Task.detached { photos.image(id, maxPixelSize: px) }.value
            loaded = true
        }
    }
}

/// Add or edit one measurement: date, the five sites in cm, a note and up to
/// `BodyMeasurementEntry.maxPhotos` photos from the library. Form rows (not centered).
struct MeasurementEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(MeasurementFeatureStore.self) private var measurementStore: MeasurementFeatureStore?
    let entry: BodyMeasurementEntry?

    @State private var date = Date.now
    @State private var texts: [BodyMeasurementSite: String] = [:]
    @State private var note = ""
    @State private var photoIds: [String] = []
    /// Photos added in this sheet: deleted again if it is cancelled.
    @State private var addedIds: [String] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var showInvalid = false
    @State private var didLoad = false

    private func parsed(_ site: BodyMeasurementSite) -> Double? {
        texts[site].flatMap { Double($0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")) }
    }

    private var draft: BodyMeasurementEntry {
        var e = BodyMeasurementEntry(
            id: entry?.id ?? UUID().uuidString, recordedAt: date, note: note,
            photoIds: photoIds, updatedAt: entry?.updatedAt ?? date)
        for site in BodyMeasurementSite.allCases { e.set(site, parsed(site)) }
        return e
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(String(localized: "date", bundle: .module), selection: $date, in: ...Date.now,
                               displayedComponents: .date)
                    ForEach(BodyMeasurementSite.allCases, id: \.self) { site in
                        HStack {
                            Text(MeasurementFormat.site(site))
                            Spacer()
                            TextField(String(localized: "measurementCmUnit", bundle: .module), text: Binding(
                                get: { texts[site] ?? "" }, set: { texts[site] = $0 }))
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .multilineTextAlignment(.trailing)
                                .frame(maxWidth: 90)
                                .accessibilityIdentifier("measurement.\(site.rawValue)")
                            Text("measurementCmUnit", bundle: .module).foregroundStyle(.secondary)
                        }
                    }
                    TextField(String(localized: "notes", bundle: .module), text: $note)
                    if showInvalid {
                        Text("measurementNeedsValue", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } footer: {
                    Text("measurementHowTo", bundle: .module)
                }

                Section {
                    if !photoIds.isEmpty, let store = measurementStore {
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(photoIds, id: \.self) { id in
                                    ProgressPhotoThumbnail(id: id, photos: store.photos)
                                        .overlay(alignment: .topTrailing) {
                                            Button { remove(id) } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .symbolRenderingMode(.palette)
                                                    .foregroundStyle(.white, .black.opacity(0.6))
                                            }
                                            .buttonStyle(.plain)
                                            .padding(4)
                                            .accessibilityLabel(Text("measurementRemovePhoto", bundle: .module))
                                        }
                                }
                            }
                        }
                    }
                    if photoIds.count < BodyMeasurementEntry.maxPhotos {
                        PhotosPicker(selection: $picked,
                                     maxSelectionCount: BodyMeasurementEntry.maxPhotos - photoIds.count,
                                     matching: .images) {
                            Label(String(localized: "measurementAddPhoto", bundle: .module), systemImage: "photo.badge.plus")
                        }
                        .accessibilityIdentifier("measurement.addPhoto")
                    }
                } header: {
                    Text("measurementPhotos", bundle: .module)
                } footer: {
                    Text("measurementPhotosPrivacy", bundle: .module)
                }

                if let entry {
                    Section {
                        Button(role: .destructive) {
                            Task {
                                await measurementStore?.delete(id: entry.id)
                                measurementStore?.discardPhotos(addedIds)
                                dismiss()
                            }
                        } label: {
                            Text("delete", bundle: .module).frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .navigationTitle(Text("measurementEditorTitle", bundle: .module))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        measurementStore?.discardPhotos(addedIds)
                        dismiss()
                    } label: { Text("cancel", bundle: .module) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button { Task { await save() } } label: { Text("save", bundle: .module) }
                        .accessibilityIdentifier("measurement.save")
                }
            }
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                Task { await importPhotos(items) }
            }
            .onAppear(perform: fill)
        }
    }

    private func fill() {
        guard !didLoad else { return }
        didLoad = true
        guard let entry else { return }
        date = entry.recordedAt
        note = entry.note ?? ""
        photoIds = entry.photoIds
        for site in BodyMeasurementSite.allCases {
            if let v = entry.value(site) { texts[site] = formatWeight(v) }
        }
    }

    private func remove(_ id: String) {
        photoIds.removeAll { $0 == id }
        // A photo added in this sheet goes now; an older one when the entry is saved.
        if addedIds.contains(id) {
            addedIds.removeAll { $0 == id }
            measurementStore?.discardPhotos([id])
        }
    }

    private func importPhotos(_ items: [PhotosPickerItem]) async {
        guard let store = measurementStore else { return }
        for item in items where photoIds.count < BodyMeasurementEntry.maxPhotos {
            guard let raw = try? await item.loadTransferable(type: Data.self) else { continue }
            let jpeg = await Task.detached { ProgressPhotoStore.jpeg(from: raw) }.value
            guard let jpeg, let id = store.addPhoto(jpeg) else { continue }
            photoIds.append(id)
            addedIds.append(id)
        }
    }

    private func save() async {
        let e = draft
        // A value typed but out of range (or not a number) is an error, not a silent drop.
        let typedBad = BodyMeasurementSite.allCases.contains { site in
            let t = (texts[site] ?? "").trimmingCharacters(in: .whitespaces)
            return !t.isEmpty && e.value(site) == nil
        }
        guard e.hasContent, !typedBad else { showInvalid = true; return }
        guard let store = measurementStore else { return }
        if await store.save(e) { dismiss() }
    }
}
