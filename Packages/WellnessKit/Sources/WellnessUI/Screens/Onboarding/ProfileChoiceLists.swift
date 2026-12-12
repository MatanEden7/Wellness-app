import SwiftUI
import WellnessModels
import WellnessDomain

// Equipment, foods to avoid and injuries: asked in onboarding (where they can be
// skipped, O-4) and editable afterwards in Profile settings, so "you can change
// this later" is true. One set of rows for both places.

/// Toggle rows for the equipment the person owns.
struct EquipmentToggles: View {
    @Binding var selection: Set<Equipment>

    var body: some View {
        ForEach(Equipment.allCases, id: \.self) { item in
            Toggle(equipmentLabel(item), isOn: Binding(
                get: { selection.contains(item) },
                set: { on in
                    if on { selection.insert(item) } else { selection.remove(item) }
                }
            ))
        }
    }
}

/// Toggle rows for the allergens to leave out.
struct ExclusionToggles: View {
    @Binding var selection: Set<String>

    var body: some View {
        ForEach(FoodTag.allergens, id: \.self) { tag in
            if let exId = tag.exclusionId {
                Toggle(isOn: Binding(
                    get: { selection.contains(exId) },
                    set: { on in
                        if on { selection.insert(exId) } else { selection.remove(exId) }
                    }
                )) {
                    Text(exclusionLabel(exId))
                }
            }
        }
    }
}

/// Toggle rows for body parts with an injury.
struct InjuryToggles: View {
    @Binding var selection: Set<BodyPart>
    let language: AppLanguage

    var body: some View {
        ForEach(BodyPart.allCases, id: \.self) { part in
            Toggle(part.label(language), isOn: Binding(
                get: { selection.contains(part) },
                set: { on in
                    if on { selection.insert(part) } else { selection.remove(part) }
                }
            ))
        }
    }
}

/// Profile settings: one row that opens equipment, foods to avoid and injuries.
struct ProfileDetailsEditor: View {
    @Binding var equipment: Set<Equipment>
    @Binding var exclusions: Set<String>
    @Binding var injuries: Set<BodyPart>
    let language: AppLanguage

    var body: some View {
        NavigationLink {
            Form {
                Section {
                    EquipmentToggles(selection: $equipment)
                } header: {
                    Text("onboardingEquipment", bundle: .module)
                }
            }
            .navigationTitle(Text("onboardingEquipment", bundle: .module))
        } label: {
            LabeledContent(String(localized: "onboardingEquipment", bundle: .module),
                           value: equipment.isEmpty ? String(localized: "onboardingEquipmentBodyweight", bundle: .module) : "\(equipment.count)")
        }
        NavigationLink {
            Form {
                Section {
                    ExclusionToggles(selection: $exclusions)
                } header: {
                    Text("onboardingExclusions", bundle: .module)
                }
            }
            .navigationTitle(Text("onboardingExclusions", bundle: .module))
        } label: {
            LabeledContent(String(localized: "onboardingExclusions", bundle: .module), value: "\(exclusions.count)")
        }
        NavigationLink {
            Form {
                Section {
                    InjuryToggles(selection: $injuries, language: language)
                } header: {
                    Text("onboardingInjuries", bundle: .module)
                }
            }
            .navigationTitle(Text("onboardingInjuries", bundle: .module))
        } label: {
            LabeledContent(String(localized: "onboardingInjuries", bundle: .module), value: "\(injuries.count)")
        }
    }
}

func equipmentLabel(_ e: Equipment) -> String {
    switch e {
    case .bodyweight:  String(localized: "onboardingEquipmentBodyweight", bundle: .module)
    case .dumbbells:   String(localized: "onboardingEquipmentDumbbells", bundle: .module)
    case .barbellRack: String(localized: "onboardingEquipmentBarbell", bundle: .module)
    case .machines:    String(localized: "onboardingEquipmentMachines", bundle: .module)
    case .bands:       String(localized: "onboardingEquipmentBands", bundle: .module)
    case .kettlebells: String(localized: "onboardingEquipmentKettlebells", bundle: .module)
    case .cable:       String(localized: "onboardingEquipmentCable", bundle: .module)
    case .pullupBar:   String(localized: "onboardingEquipmentPullup", bundle: .module)
    }
}

func exclusionLabel(_ id: String) -> String {
    switch id {
    case "dairy":     String(localized: "onboardingExclusionsDairy", bundle: .module)
    case "gluten":    String(localized: "onboardingExclusionsGluten", bundle: .module)
    case "nuts":      String(localized: "onboardingExclusionsNuts", bundle: .module)
    case "eggs":      String(localized: "onboardingExclusionsEggs", bundle: .module)
    case "shellfish": String(localized: "onboardingExclusionsShellfish", bundle: .module)
    case "soy":       String(localized: "onboardingExclusionsSoy", bundle: .module)
    case "sesame":    String(localized: "onboardingExclusionsSesame", bundle: .module)
    default:          id.capitalized
    }
}

/// Turns the edited sets back into profile ids, keeping the stored order and any
/// id this build doesn't know (an older or newer catalog), so an edit never
/// drops data it can't show.
enum ProfileDetailsMerge {
    static func equipment(_ stored: [String], edited: Set<Equipment>) -> [String] {
        merge(stored, known: Set(Equipment.allCases.map(\.profileId)),
              edited: Equipment.allCases.filter(edited.contains).map(\.profileId))
    }

    static func injuries(_ stored: [String], edited: Set<BodyPart>) -> [String] {
        merge(stored, known: Set(BodyPart.allCases.map(\.profileId)),
              edited: BodyPart.allCases.filter(edited.contains).map(\.profileId))
    }

    static func ids(_ stored: [String], edited: Set<String>) -> [String] {
        let known = Set(FoodTag.allergens.compactMap(\.exclusionId))
        return merge(stored, known: known, edited: edited.sorted())
    }

    private static func merge(_ stored: [String], known: Set<String>, edited: [String]) -> [String] {
        let editedSet = Set(edited)
        let kept = stored.filter { !known.contains($0) || editedSet.contains($0) }
        let added = edited.filter { !stored.contains($0) }
        return kept + added
    }
}
