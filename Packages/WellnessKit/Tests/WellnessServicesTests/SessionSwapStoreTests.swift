import Testing
import Foundation
import WellnessTestSupport
@testable import WellnessServices

@Suite("Session swap store (W-3)")
struct SessionSwapStoreTests {
    @Test("a swap is remembered for its session only")
    func perSession() {
        let store = SessionSwapStore(defaults: TestDefaults.make())
        store.record(sessionId: "s1", originalId: "bench", replacementId: "pushup")
        #expect(store.swaps(forSession: "s1") == ["bench": "pushup"])
        #expect(store.swaps(forSession: "s2").isEmpty)
    }

    @Test("a swap of a swap points at the plan's exercise; swapping back forgets it")
    func chainAndUndo() {
        let store = SessionSwapStore(defaults: TestDefaults.make())
        store.record(sessionId: "s", originalId: "bench", replacementId: "pushup")
        store.record(sessionId: "s", originalId: "pushup", replacementId: "dbPress")
        #expect(store.swaps(forSession: "s") == ["bench": "dbPress"])
        store.record(sessionId: "s", originalId: "dbPress", replacementId: "bench")
        #expect(store.swaps(forSession: "s").isEmpty)
    }

    @Test("only the most recent sessions are kept")
    func bounded() {
        let store = SessionSwapStore(defaults: TestDefaults.make())
        for i in 0..<(SessionSwapStore.keptSessions + 5) {
            store.record(sessionId: "s\(i)", originalId: "a", replacementId: "b")
        }
        #expect(store.swaps(forSession: "s0").isEmpty)
        #expect(store.swaps(forSession: "s\(SessionSwapStore.keptSessions + 4)") == ["a": "b"])
    }
}
