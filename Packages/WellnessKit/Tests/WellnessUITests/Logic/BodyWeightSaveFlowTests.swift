import Testing
@testable import WellnessUI

/// A new weigh-in reaches Home at once, even while the Apple Health write is still
/// pending (it used to wait for Health, so Home only updated after a delete).
@Suite("Body weight — save tells the screen before Apple Health")
@MainActor
struct BodyWeightSaveFlowTests {
    @Test("a new weigh-in notifies before the Health write finishes")
    func notifiesFirst() async {
        var notified = 0
        var mirrored = false
        let (gate, release) = AsyncStream<Void>.makeStream()
        let task = BodyWeightSaveFlow.finish(isNew: true, notify: { notified += 1 }) {
            for await _ in gate {}
            mirrored = true
        }
        #expect(notified == 1)
        #expect(!mirrored)
        release.finish()
        await task?.value
        #expect(mirrored)
        #expect(notified == 1)
    }

    @Test("an edit notifies and writes nothing to Health")
    func editSkipsHealth() async {
        var notified = 0
        var mirrored = false
        let task = BodyWeightSaveFlow.finish(isNew: false, notify: { notified += 1 }) { mirrored = true }
        #expect(task == nil)
        #expect(notified == 1)
        #expect(!mirrored)
    }
}
