import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessDomain

@Suite("Apple Health merge — nothing counted twice")
struct HealthMergeTests {
    // MARK: Sleep

    @Test("Watch stages with short awake gaps become one night")
    func stagesJoinIntoANight() throws {
        let samples = [
            HealthSleepSample(start: at(2026, 3, 9, 23), end: at(2026, 3, 10, 2)),
            HealthSleepSample(start: at(2026, 3, 10, 2, 20), end: at(2026, 3, 10, 6, 30)),
        ]
        let nights = HealthMerge.nights(from: samples)
        let night = try #require(nights.first)
        #expect(nights.count == 1)
        #expect(night.startedAt == at(2026, 3, 9, 23))
        #expect(night.endedAt == at(2026, 3, 10, 6, 30))
        #expect(night.isImported)
    }

    @Test("iPhone and Watch recording the same night collapse into one")
    func overlappingSourcesCollapse() {
        let samples = [
            HealthSleepSample(start: at(2026, 3, 9, 23), end: at(2026, 3, 10, 7)),
            HealthSleepSample(start: at(2026, 3, 9, 23, 30), end: at(2026, 3, 10, 6)),
        ]
        #expect(HealthMerge.nights(from: samples).count == 1)
    }

    @Test("a short doze and the app's own writes are not nights")
    func dozesAndOwnWritesSkipped() {
        let samples = [
            HealthSleepSample(start: at(2026, 3, 10, 15), end: at(2026, 3, 10, 15, 30)),
            HealthSleepSample(start: at(2026, 3, 8, 23), end: at(2026, 3, 9, 7), isFromThisApp: true),
        ]
        #expect(HealthMerge.nights(from: samples).isEmpty)
    }

    @Test("a night logged in the app wins over the Health night it overlaps")
    func loggedNightWins() {
        let logged = [Fixture.sleep(id: "mine", startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 7))]
        let imported = HealthMerge.nights(from: [
            HealthSleepSample(start: at(2026, 3, 9, 23, 15), end: at(2026, 3, 10, 6, 45)),
            HealthSleepSample(start: at(2026, 3, 8, 23), end: at(2026, 3, 9, 7)),
        ])
        let merged = HealthMerge.sleep(logged: logged, imported: imported)
        #expect(merged.map(\.id).first == "mine")
        #expect(merged.count == 2)
        #expect(merged[1].isImported)
    }

    // MARK: Weight

    @Test("a logged weigh-in hides Health's weigh-in on the same day")
    func loggedWeighInWins() {
        let logged = [Fixture.bodyWeight(id: "mine", recordedAt: at(2026, 3, 10, 8), kg: 80)]
        let imported = HealthMerge.weighIns(from: [
            HealthWeightSample(id: "a", date: at(2026, 3, 10, 7), kg: 80.4),
            HealthWeightSample(id: "b", date: at(2026, 3, 9, 7), kg: 80.6),
            HealthWeightSample(id: "c", date: at(2026, 3, 8, 7), kg: 80.1, isFromThisApp: true),
            HealthWeightSample(id: "d", date: at(2026, 3, 7, 7), kg: 12),
        ])
        let merged = HealthMerge.weighIns(logged: logged, imported: imported, calendar: .wellnessGregorian)
        #expect(merged.map(\.id) == ["mine", "hk:b"])
    }

    // MARK: Workouts

    @Test("a Watch recording of a logged session is matched, not listed twice")
    func watchRecordingMatchesSession() {
        let session = Fixture.session(id: "s", startedAt: at(2026, 3, 10, 18), endedAt: at(2026, 3, 10, 19))
        let watch = HealthWorkout(id: "w", activity: .strength,
                                  start: at(2026, 3, 10, 18, 2), end: at(2026, 3, 10, 19, 5),
                                  energyKcal: 320, averageHeartRate: 118, sourceName: "Workout")
        let run = HealthWorkout(id: "r", activity: .running,
                                start: at(2026, 3, 9, 7), end: at(2026, 3, 9, 7, 40), sourceName: "Workout")
        let own = HealthWorkout(id: "o", activity: .strength,
                                start: at(2026, 3, 8, 18), end: at(2026, 3, 8, 19),
                                sourceName: "Wellness", isFromThisApp: true)
        #expect(HealthMerge.workouts([watch, run, own], excluding: [session]).map(\.id) == ["r"])
        #expect(HealthMerge.watchRecording(of: session, in: [run, watch])?.id == "w")
    }

    @Test("a short overlap at the edges is two different workouts")
    func edgeOverlapIsNotAMatch() {
        let session = Fixture.session(startedAt: at(2026, 3, 10, 18), endedAt: at(2026, 3, 10, 19))
        let walk = HealthWorkout(id: "w", activity: .walking,
                                 start: at(2026, 3, 10, 18, 50), end: at(2026, 3, 10, 19, 50), sourceName: "Workout")
        #expect(HealthMerge.matchingSession(for: walk, in: [session]) == nil)
    }
}
