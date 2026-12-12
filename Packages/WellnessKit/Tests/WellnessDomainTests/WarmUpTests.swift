import Testing
@testable import WellnessDomain

@Suite("Warm-up sets")
struct WarmUpTests {
    @Test("about half and three quarters of the working weight, on the 2.5 kg grid", arguments: [
        (100.0, [50.0, 75.0]),
        (62.5, [32.5, 47.5]),
        (20.0, [10.0, 15.0]),
        (7.5, [5.0]),        // half rounds to 5 = the 75% one: no repeats
        (5.0, []),           // too light for a ramp
    ])
    func ramp(working: Double, expected: [Double]) {
        #expect(WarmUp.weights(forWorkingWeight: working) == expected)
    }
}
