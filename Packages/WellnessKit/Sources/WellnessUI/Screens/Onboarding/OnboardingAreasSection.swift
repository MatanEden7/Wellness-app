import SwiftUI
import WellnessModels
import WellnessServices

/// "What do you want to track?" on the goal step (L14, onboarding option 2): a
/// multi-select, everything ticked, so one tap on Next keeps the full app. At least
/// one of Meals / Workouts / Sleep stays ticked; the last one can't be unticked and
/// says why. Form rows, so not centered.
struct OnboardingAreasSection: View {
    @Binding var areas: AreaChoices

    var body: some View {
        Section {
            ForEach(OnboardingAreas.offered, id: \.self) { area in
                let on = areas.shows(area)
                let locked = on && !areas.canHide(area)
                Button {
                    areas = areas.setting(area, shown: !on)
                } label: {
                    HStack {
                        Label(AreaChoicesSection.title(area), systemImage: AreaChoicesSection.icon(area))
                            .foregroundStyle(.primary)
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(on ? Color.accentColor : Color.secondary)
                            .accessibilityHidden(true)
                    }
                }
                .disabled(locked)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("onboarding.area.\(area.rawValue)")
            }
        } header: {
            Text("onboardingAreasQuestion", bundle: .module)
        } footer: {
            if areas.shownMainAreas.count == 1 {
                Text("areaLastMainReason", bundle: .module)
            } else {
                Text("onboardingAreasFooter", bundle: .module)
            }
        }
    }
}
