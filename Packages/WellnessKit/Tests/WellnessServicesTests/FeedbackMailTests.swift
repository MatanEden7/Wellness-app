import Testing
import Foundation
@testable import WellnessServices

@Suite("Feedback mail (L6)")
struct FeedbackMailTests {
    private let device = FeedbackMail.DeviceInfo(
        appVersion: "1.0", build: "42", systemVersion: "26.1.0", model: "iPhone17,1")

    private func mail(to recipient: String = "hello@example.com") -> FeedbackMail {
        FeedbackMail(recipient: recipient, appName: "WellnessX", subject: "משוב",
                     prompt: "כתבו כאן:", detailsHeader: "פרטים טכניים:", device: device)
    }

    @Test("the body carries app version, build, iOS version and model — nothing else")
    func bodyHasOnlyTechnicalDetails() {
        let m = mail()
        #expect(m.subject == "WellnessX — משוב")
        #expect(m.body.hasPrefix("כתבו כאן:"))
        #expect(m.body.contains("WellnessX 1.0 (42)"))
        #expect(m.body.contains("iOS 26.1.0"))
        #expect(m.body.hasSuffix("iPhone17,1"))
        // Prompt, blank lines for the user, separator, header and three detail lines.
        #expect(m.body.components(separatedBy: "\n").count == 9)
    }

    @Test("the mailto link keeps recipient, subject and body intact")
    func mailtoRoundTrip() throws {
        let url = try #require(mail().mailtoURL)
        let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
        #expect(components.scheme == "mailto")
        #expect(components.path == "hello@example.com")
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(items["subject"] == "WellnessX — משוב")
        #expect(items["body"] == mail().body)
    }

    @Test("the legal placeholder is not a valid recipient")
    func placeholderIsNotAnAddress() {
        #expect(mail().hasValidRecipient)
        #expect(!mail(to: "[כתובת דוא\"ל]").hasValidRecipient)
        #expect(!mail(to: "no-at-sign").hasValidRecipient)
    }

    @Test("this device's details are never empty")
    func currentDevice() {
        let info = FeedbackMail.DeviceInfo.current
        #expect(!info.model.isEmpty)
        #expect(!info.systemVersion.isEmpty)
    }
}
