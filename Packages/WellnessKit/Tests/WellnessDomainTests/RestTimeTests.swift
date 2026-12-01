import Testing
import WellnessDomain

@Suite("Rest time")
struct RestTimeTests {
    @Test func resolveRestSecondsFunction() {
        #expect(resolveRestSeconds(explicitSeconds: 120, reps: 5, globalDefaultSeconds: 90) == 120)
        #expect(resolveRestSeconds(explicitSeconds: nil, reps: 5, globalDefaultSeconds: 90) == 180)
        #expect(resolveRestSeconds(explicitSeconds: nil, reps: 12, globalDefaultSeconds: 90) == 90)
        #expect(resolveRestSeconds(explicitSeconds: nil, reps: nil, globalDefaultSeconds: 90) == 90)
        #expect(resolveRestSeconds(explicitSeconds: nil, reps: 15, globalDefaultSeconds: 90) == 60)
    }

    @Test func formatRestFunction() {
        #expect(formatRest(90) == "1:30")
        #expect(formatRest(120) == "2:00")
        #expect(formatRest(225) == "3:45")
    }
}
