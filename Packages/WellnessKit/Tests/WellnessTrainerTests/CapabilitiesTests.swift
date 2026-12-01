import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer
import WellnessSync

@Suite("Capabilities")
struct CapabilitiesTests {
    @Test("presets grow strictly: viewer ⊂ coach ⊂ manager")
    func presetsAreNested() {
        #expect(LinkPreset.viewer.capabilities.isSubset(of: LinkPreset.coach.capabilities))
        #expect(LinkPreset.coach.capabilities.isSubset(of: LinkPreset.manager.capabilities))
    }

    @Test("viewer can read but never write")
    func viewerIsReadOnly() {
        #expect(LinkPreset.viewer.capabilities.allSatisfy { !$0.isWrite })
    }

    @Test("only manager may write nutrition targets")
    func onlyManagerWritesTargets() {
        #expect(!LinkPreset.viewer.allowsWrite(.writeTargets))
        #expect(!LinkPreset.coach.capabilities.contains(.writeTargets))
        #expect(LinkPreset.manager.capabilities.contains(.writeTargets))
    }

    @Test("every preset granting read:workouts also grants read:templates", arguments: LinkPreset.allCases)
    func everyPresetHoldsTheTemplateInvariant(_ preset: LinkPreset) {
        // R21: WorkoutStore.load() calls allWorkoutTemplates() unconditionally and
        // WorkoutSession.templateId is non-optional. A grant with workouts but not
        // templates does not degrade — the screen breaks.
        #expect(CapabilityInvariant.workoutsImplyTemplates(preset.capabilities),
                "\(preset) grants workouts without templates")
    }

    @Test("every preset can read whatever it can write", arguments: LinkPreset.allCases)
    func everyPresetHoldsTheWriteInvariant(_ preset: LinkPreset) {
        #expect(CapabilityInvariant.writesImplyReads(preset.capabilities),
                "\(preset) can write something it cannot read")
    }

    @Test("no capability exists for logging someone else's sleep or body weight")
    func noWriteSleepOrBodyweight() {
        let names = Capability.allCases.map(\.rawValue)
        #expect(!names.contains("write:sleep"))
        #expect(!names.contains("write:bodyweight"))
        #expect(!names.contains("read:chat"))
    }

    @Test("a frozen grant ignores later changes to its preset")
    func grantIsFrozen() {
        // D6: the trainee agreed to a specific set. Rehydrating a stored grant must
        // return that set, not whatever the preset means today.
        let stored = GrantedCapabilities(preset: .manager, capabilities: [.readMeals])
        #expect(stored.capabilities == [.readMeals])
        #expect(!stored.allows(.writeTargets))
    }

    @Test("visibility floor hides rows by their own date, not their edit date")
    func floorUsesOccurrenceDate() {
        // R13: a meal dated 2024 but edited last week must stay hidden behind a
        // 2026 floor. The floor is on occurredOn, never updatedAt.
        let grant = GrantedCapabilities(freezing: .coach, visibleFrom: at(1000))
        #expect(grant.allows(.readMeals, occurredOn: at(2000)))
        #expect(!grant.allows(.readMeals, occurredOn: at(500)))
    }

    @Test("no floor means everything is visible")
    func noFloorShowsAll() {
        let grant = GrantedCapabilities(freezing: .coach)
        #expect(grant.allows(.readMeals, occurredOn: at(-99999)))
    }

    @Test("a rehydrated grant that breaks the capability invariant is repaired, never widened")
    func rehydratedGrantHoldsTheInvariant() {
        let broken = GrantedCapabilities(
            preset: .coach,
            capabilities: [.readWorkouts, .writeWorkouts, .readMeals, .writeMeals, .writeTargets]
        )
        #expect(CapabilityInvariant.holds(for: broken.capabilities))
        #expect(!broken.allows(.readWorkouts))        // no read:templates
        #expect(!broken.allows(.writeWorkouts))       // stranded by that
        #expect(!broken.allows(.writeTargets))        // no read:targets
        #expect(broken.allows(.readMeals) && broken.allows(.writeMeals))
    }

    @Test("a valid grant passes through untouched", arguments: LinkPreset.allCases)
    func validGrantUnchanged(_ preset: LinkPreset) {
        let g = GrantedCapabilities(preset: preset, capabilities: preset.capabilities)
        #expect(g.capabilities == preset.capabilities)
    }
}

private extension LinkPreset {
    func allowsWrite(_ c: Capability) -> Bool { capabilities.contains(c) }
}
