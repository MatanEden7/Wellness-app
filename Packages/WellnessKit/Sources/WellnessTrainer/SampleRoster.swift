import Foundation

/// The roster's data source before accounts exist.
///
/// Everything here is derived from `SampleClientData`, which generates real
/// `WorkoutSession`, `Meal`, `SleepEntry` and `ScheduledEvent` values from the
/// actual food and exercise catalogs — eight weeks of history plus two weeks of
/// plan, per client. Nothing is hand-written, so a coach's view and what the
/// client "did" cannot drift apart.
///
/// It is fixture data and the UI labels it as such. It disappears the moment
/// real linking lands.
public enum SampleRoster {

    public static let isSampleData = true

    public static func clients(now: Date = .now) -> [RosterEntry] {
        SampleClientData.personas.map {
            SampleClientData.dataset(for: $0.id, now: now).rosterEntry(now: now)
        }
    }

    /// Triage-ordered, which is how the roster actually presents them.
    public static func triaged(now: Date = .now) -> [RosterEntry] {
        RosterAnalytics.triageOrder(clients(now: now))
    }

    public static func dataset(for traineeId: String, now: Date = .now) -> ClientDataset {
        SampleClientData.dataset(for: traineeId, now: now)
    }

    public static func activity(for traineeId: String, now: Date = .now) -> ClientActivity {
        dataset(for: traineeId, now: now).activity(now: now)
    }
}
