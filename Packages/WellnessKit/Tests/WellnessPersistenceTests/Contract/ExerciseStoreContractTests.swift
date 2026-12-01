import Testing
import Foundation
import WellnessModels
import WellnessPersistence
import WellnessTestSupport

@Suite("ExerciseStore contract")
struct ExerciseStoreContractTests {

    @Test("insert stores every field and every read method finds it", arguments: StoreBackend.allCases)
    func insertRoundTrips(backend: StoreBackend) async throws {
        let exercises = try backend.makeStores().exercises
        let bench = Fixture.exercise(
            id: "bench", name: "Bench Press", primaryMuscle: "chest", unit: "kg", notes: "Retract scapulae",
            equipment: [.barbellRack], movementPattern: .horizontalPush,
            mechanic: .compound, loadClass: .benchPattern)
        try await exercises.insertExercise(bench)

        #expect(try await exercises.exercise(byId: "bench") == bench)
        #expect(try await exercises.allExercises() == [bench])
        #expect(try await exercises.exercise(byId: "missing") == nil)
    }

    @Test("insert of an existing id upserts instead of duplicating", arguments: StoreBackend.allCases)
    func insertUpserts(backend: StoreBackend) async throws {
        let exercises = try backend.makeStores().exercises
        try await exercises.insertExercise(Fixture.exercise(id: "e", name: "Old"))
        try await exercises.insertExercise(Fixture.exercise(id: "e", name: "New"))

        #expect(try await exercises.allExercises().map(\.name) == ["New"])
    }

    @Test("update rewrites the stored content", arguments: StoreBackend.allCases)
    func updateRewrites(backend: StoreBackend) async throws {
        let exercises = try backend.makeStores().exercises
        try await exercises.insertExercise(Fixture.exercise(id: "e", name: "Squat", primaryMuscle: "quads"))

        var edited = Fixture.exercise(id: "e", name: "Front Squat", primaryMuscle: "quads")
        edited.unit = "lb"
        edited.equipment = [.barbellRack]
        try await exercises.updateExercise(edited)

        let stored = try #require(try await exercises.exercise(byId: "e"))
        #expect(stored.name == "Front Squat")
        #expect(stored.unit == "lb")
        #expect(stored.equipment == [.barbellRack])
        #expect(try await exercises.allExercises().count == 1)
    }

    @Test("update of an id that does not exist stores nothing", arguments: StoreBackend.allCases)
    func updateOfMissingIsNoOp(backend: StoreBackend) async throws {
        let exercises = try backend.makeStores().exercises
        try await exercises.updateExercise(Fixture.exercise(id: "ghost"))
        #expect(try await exercises.allExercises().isEmpty)
    }

    @Test("delete hides the row from every read method", arguments: StoreBackend.allCases)
    func deleteHidesFromEveryRead(backend: StoreBackend) async throws {
        let exercises = try backend.makeStores().exercises
        try await exercises.insertExercise(Fixture.exercise(id: "gone"))
        try await exercises.insertExercise(Fixture.exercise(id: "kept"))

        try await exercises.deleteExercise(id: "gone")

        #expect(try await exercises.exercise(byId: "gone") == nil)
        #expect(try await exercises.allExercises().map(\.id) == ["kept"])
    }

    @Test("re-inserting a deleted id revives it", arguments: StoreBackend.allCases)
    func reinsertRevives(backend: StoreBackend) async throws {
        let exercises = try backend.makeStores().exercises
        try await exercises.insertExercise(Fixture.exercise(id: "e", name: "Squat"))
        try await exercises.deleteExercise(id: "e")
        try await exercises.insertExercise(Fixture.exercise(id: "e", name: "Squat v2"))

        #expect(try await exercises.allExercises().map(\.name) == ["Squat v2"])
    }
}
