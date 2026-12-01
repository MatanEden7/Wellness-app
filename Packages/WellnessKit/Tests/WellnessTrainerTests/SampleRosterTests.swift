import Testing
import Foundation
import WellnessModels
import WellnessTestSupport
@testable import WellnessTrainer

@Suite("Sample roster")
struct SampleRosterTests {
    @Test("roster is triage-ordered from generated data")
    func rosterIsTriaged() {
        let order = SampleRoster.triaged(now: morning).map(\.verdict)
        #expect(order.first == .disengaging)
        #expect(order.last == .onTrack)
    }

    @Test("sample data is flagged as sample data")
    func sampleIsMarked() {
        #expect(SampleRoster.isSampleData)
    }

    @Test("a single client's dataset and activity are the generator's, for the time given")
    func clientAccessorsDelegateToTheGenerator() {
        let direct = SampleClientData.dataset(for: "sample-4", now: morning)
        let viaRoster = SampleRoster.dataset(for: "sample-4", now: morning)
        #expect(viaRoster.traineeId == "sample-4")
        #expect(viaRoster.workouts.map(\.id) == direct.workouts.map(\.id))
        let activity = SampleRoster.activity(for: "sample-4", now: morning)
        #expect(activity.items.count == direct.activity(now: morning).items.count)
        #expect(!activity.items.isEmpty)
    }

    @Test("the roster lists every persona, each with its own verdict")
    func rosterHasEveryPersona() {
        let clients = SampleRoster.clients(now: morning)
        #expect(clients.map(\.traineeId) == SampleClientData.personas.map(\.id))
        #expect(Set(clients.map(\.verdict)) == [.disengaging, .planNeedsChanging, .notFollowing, .onTrack])
    }
}
