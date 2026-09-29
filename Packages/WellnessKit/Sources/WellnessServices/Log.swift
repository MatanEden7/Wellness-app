import os

/// Shared `os.Logger`s. Interpolate anything user-derived with
/// `privacy: .private` (the default for non-scalars) so nothing personal ships in
/// Release logs (SEC-5), and log failures instead of swallowing them (ARC-7).
public enum Log {
    private static let subsystem = "com.matan.wellness"
    public static let notifications = Logger(subsystem: subsystem, category: "notifications")
    public static let calendar = Logger(subsystem: subsystem, category: "calendar")
    public static let setup = Logger(subsystem: subsystem, category: "setup")
    public static let app = Logger(subsystem: subsystem, category: "app")
}
