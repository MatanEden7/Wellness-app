import SwiftUI

/// "Added 3 foods · Undo" after a quick multi-add; one tap takes the whole step back.
/// A centered capsule over the list; VoiceOver reads it as one element with an
/// Undo action.
struct MealsUndoToast: View {
    let count: Int
    let onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text("multiAddedToast \(count)", bundle: .module)
                .font(.subheadline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Button(action: onUndo) {
                Text("mealsUndo", bundle: .module).font(.subheadline.weight(.semibold))
            }
            .accessibilityIdentifier("meals.undo")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.12), radius: 8, y: 2)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("mealsUndo", bundle: .module), onUndo)
        .accessibilityIdentifier("meals.undoToast")
    }
}
