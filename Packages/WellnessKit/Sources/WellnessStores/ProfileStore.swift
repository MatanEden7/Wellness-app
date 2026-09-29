import Foundation
import Observation
import os
import WellnessModels
import WellnessPersistence

@MainActor @Observable
public final class ProfileFeatureStore {
    public private(set) var profile: UserProfile?
    public private(set) var isLoading = false

    /// True after a failed load/save (ARC-7); screens show an alert and reset it.
    public var didFail = false

    private let store: any UserProfileStore
    private static let log = Logger(subsystem: "com.matan.wellnessx", category: "profile")

    public init(store: any UserProfileStore) {
        self.store = store
    }

    public func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            profile = try await store.profile()
        } catch {
            Self.log.error("load profile failed: \(String(describing: error), privacy: .public)")
            didFail = true
        }
    }

    public func save(_ profile: UserProfile) async throws {
        try await store.saveProfile(profile)
        self.profile = profile
    }

    public func delete() async throws {
        try await store.deleteProfile()
        profile = nil
    }

    public var hasProfile: Bool { profile != nil }
}
