import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessStores

@Suite("Sleep — SleepFeatureStore")
struct SleepStoreTests {

    @Test("startSleep creates active entry")
    @MainActor func startSleep() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 23, 30))
        let entry = try await h.sleep.startSleep()
        #expect(h.sleep.activeSleep?.id == entry.id)
        #expect(entry.endedAt == nil)
        #expect(entry.startedAt == at(2026, 3, 10, 23, 30))   // stamped from the injected clock
    }

    @Test("stopSleep sets endedAt and clears active")
    @MainActor func stopSleep() async throws {
        let h = try StoreHarness(now: at(2026, 3, 10, 23, 30))
        let entry = try await h.sleep.startSleep()
        h.clock.advance(by: 8 * 3600)
        try await h.sleep.stopSleep(entry.id)
        #expect(h.sleep.activeSleep == nil)
        let stopped = await h.sleep.sleep(byId: entry.id)
        #expect(stopped?.endedAt == at(2026, 3, 11, 7, 30))
        #expect(stopped?.durationInHours == 8)
    }

    @Test("deleteSleep removes entry")
    @MainActor func deleteSleep() async throws {
        let h = try StoreHarness()
        let entry = try await h.sleep.startSleep()
        try await h.sleep.stopSleep(entry.id)
        try await h.sleep.deleteSleep(id: entry.id)
        #expect(h.sleep.recentEntries.isEmpty)
        #expect(try await h.data.allSleepEntries().isEmpty)
    }

    @Test("lastNightHours returns first completed entry")
    @MainActor func lastNightHours() async throws {
        let store = try StoreHarness().sleep
        try await store.insertSleep(Fixture.sleep(
            id: "s1", startedAt: at(2026, 3, 9, 23), endedAt: at(2026, 3, 10, 7)))
        #expect(store.lastNightHours == 8)
    }

    @Test("weekAvgHours averages completed entries")
    @MainActor func weekAvgHours() async throws {
        let store = try StoreHarness().sleep
        for i in 0..<3 {
            // Fixed 6 h each: a wall-clock 01:00-07:00 is 5 h on the night DST starts in some zones.
            let start = at(2026, 3, 9 - i, 1)
            try await store.insertSleep(Fixture.sleep(
                id: "s\(i)", startedAt: start, endedAt: start.addingTimeInterval(6 * 3600)))
        }
        #expect(store.weekAvgHours == 6)
    }
}

@Suite("Sleep — week summary")
struct SleepWeekTests {
    @Test("week nights are the completed nights of the last 7 days")
    @MainActor func weekNights() async throws {
        let now = at(2026, 3, 10, 9)
        let h = try StoreHarness(now: now)
        func night(_ id: String, daysAgo: Int, hours: Double) -> SleepEntry {
            let start = now.addingTimeInterval(-Double(daysAgo) * 86_400 - 10 * 3600)
            return Fixture.sleep(id: id, startedAt: start, endedAt: start.addingTimeInterval(hours * 3600))
        }
        try await h.data.insertSleepEntry(night("a", daysAgo: 1, hours: 8))
        try await h.data.insertSleepEntry(night("b", daysAgo: 3, hours: 6))
        try await h.data.insertSleepEntry(night("old", daysAgo: 9, hours: 10))       // outside the week
        try await h.data.insertSleepEntry(Fixture.sleep(id: "open", startedAt: now))     // still sleeping
        await h.sleep.load()
        #expect(Set(h.sleep.weekNights.map(\.id)) == ["a", "b"])
        #expect(h.sleep.weekTotalHours == 14)
        #expect(h.sleep.weekNightAverageHours == 7)
    }
}
