import SwiftUI
import WellnessModels
import WellnessStores

/// What the copy sheet copies (F2): every logged meal of a day, or one meal.
enum MealCopySubject: Identifiable {
    case day(Int, mealCount: Int)
    case meal(Meal)

    var id: String {
        switch self {
        case .day(let date, _): "day-\(date)"
        case .meal(let meal): "meal-\(meal.id)"
        }
    }

    var sourceDate: Int {
        switch self {
        case .day(let date, _): date
        case .meal(let meal): meal.date
        }
    }

    var mealCount: Int {
        switch self {
        case .day(_, let count): count
        case .meal: 1
        }
    }
}

/// Picks the day to copy to. A whole day can't be copied onto itself; a single
/// meal can (that is "log again").
struct CopyToDateSheet: View {
    let subject: MealCopySubject
    let onCopy: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var target: Date

    init(subject: MealCopySubject, now: Date = .now, onCopy: @escaping (Int) -> Void) {
        self.subject = subject
        self.onCopy = onCopy
        // Default: the day after the source day, or today when the source is past.
        let source = MealFeatureStore.date(from: subject.sourceDate)
        let next = Calendar.wellnessGregorian.date(byAdding: .day, value: 1, to: source) ?? source
        _target = State(initialValue: next < now ? now : next)
    }

    private var targetDay: Int { MealFeatureStore.dateInt(from: target) }
    private var isSameDay: Bool {
        if case .day = subject { return targetDay == subject.sourceDate }
        return false
    }

    var body: some View {
        Form {
            Section {
                DatePicker(
                    String(localized: "copyToDayTitle", bundle: .module),
                    selection: $target,
                    displayedComponents: .date
                )
                .datePickerStyle(.graphical)
            }
            Section {
                VStack(spacing: 4) {
                    Text("\(subject.mealCount) meals to copy", bundle: .module)
                        .font(.headline)
                    if isSameDay {
                        Text("copyPickOtherDay", bundle: .module)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle(Text("copyToDayTitle", bundle: .module))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button { dismiss() } label: { Text("cancel", bundle: .module) }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button {
                    onCopy(targetDay)
                    dismiss()
                } label: { Text("copyAction", bundle: .module) }
                .disabled(isSameDay)
            }
        }
    }
}
