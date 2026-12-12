import Foundation

/// The "Send feedback" email (L6): who it goes to and the technical details filled
/// in below the user's text — app version, iOS version and device model only.
/// Nothing from the user's data (no health data, no profile, no logs) goes in.
public struct FeedbackMail: Equatable, Sendable {
    /// What the email may carry about the device. Built by `DeviceInfo.current`
    /// in the app; tests pass their own.
    public struct DeviceInfo: Equatable, Sendable {
        public var appVersion: String
        public var build: String
        public var systemVersion: String
        /// The hardware identifier, e.g. "iPhone17,1".
        public var model: String

        public init(appVersion: String, build: String, systemVersion: String, model: String) {
            self.appVersion = appVersion
            self.build = build
            self.systemVersion = systemVersion
            self.model = model
        }

        /// This device, read from the main bundle and the system.
        public static var current: DeviceInfo {
            let info = Bundle.main.infoDictionary ?? [:]
            let os = ProcessInfo.processInfo.operatingSystemVersion
            return DeviceInfo(
                appVersion: info["CFBundleShortVersionString"] as? String ?? "—",
                build: info["CFBundleVersion"] as? String ?? "—",
                systemVersion: "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)",
                model: hardwareModel()
            )
        }

        private static func hardwareModel() -> String {
            // The simulator reports the Mac; it names the simulated device here.
            if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
                return simulated
            }
            var system = utsname()
            uname(&system)
            return withUnsafeBytes(of: &system.machine) { raw in
                String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
            }
        }
    }

    public let recipient: String
    public let subject: String
    public let body: String

    /// - Parameters:
    ///   - subject: the localized subject line (the app name is added).
    ///   - prompt: the localized line above the space the user writes in.
    ///   - detailsHeader: the localized header above the technical details.
    public init(
        recipient: String, appName: String, subject: String, prompt: String,
        detailsHeader: String, device: DeviceInfo
    ) {
        self.recipient = recipient
        self.subject = "\(appName) — \(subject)"
        self.body = [
            prompt,
            "",
            "",
            "",
            "—",
            detailsHeader,
            "\(appName) \(device.appVersion) (\(device.build))",
            "iOS \(device.systemVersion)",
            device.model,
        ].joined(separator: "\n")
    }

    /// True when the recipient looks like an email address (the legal placeholder
    /// "[…]" does not), so the release check can tell it was filled in.
    public var hasValidRecipient: Bool {
        let parts = recipient.split(separator: "@")
        return parts.count == 2 && parts[1].contains(".") && !recipient.contains(" ")
            && !recipient.hasPrefix("[")
    }

    /// A `mailto:` link with subject and body, for opening any mail app.
    public var mailtoURL: URL? {
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = recipient
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: body),
        ]
        return components.url
    }
}
