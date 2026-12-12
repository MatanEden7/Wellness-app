import SwiftUI
import WellnessServices
#if canImport(MessageUI)
import MessageUI
#endif

/// Settings → "Send feedback" (L6): Mail with the app version, iOS version and
/// device model filled in, nothing else. Without a Mail account the address is
/// copied instead, and an alert says so.
struct FeedbackButton: View {
    @State private var showComposer = false
    @State private var showCopied = false

    private var mail: FeedbackMail {
        FeedbackMail(
            recipient: LegalInfo.contactEmail,
            appName: LegalInfo.appName,
            subject: String(localized: "feedbackSubject", bundle: .module),
            prompt: String(localized: "feedbackPrompt", bundle: .module),
            detailsHeader: String(localized: "feedbackDetailsHeader", bundle: .module),
            device: .current
        )
    }

    var body: some View {
        Button {
            send()
        } label: {
            Label(String(localized: "sendFeedback", bundle: .module), systemImage: "envelope")
        }
        .accessibilityIdentifier("settings.feedback")
        #if canImport(MessageUI)
        .sheet(isPresented: $showComposer) {
            MailComposer(mail: mail) { showComposer = false }
                .ignoresSafeArea()
        }
        #endif
        .alert(Text("feedbackCopiedTitle", bundle: .module), isPresented: $showCopied) {
            Button { } label: { Text("ok", bundle: .module) }
        } message: {
            Text(String(format: String(localized: "feedbackCopiedMessage", bundle: .module), LegalInfo.contactEmail))
        }
    }

    private func send() {
        #if canImport(MessageUI)
        if MFMailComposeViewController.canSendMail() {
            showComposer = true
            return
        }
        #endif
        #if canImport(UIKit)
        UIPasteboard.general.string = LegalInfo.contactEmail
        #endif
        showCopied = true
    }
}

#if canImport(MessageUI)
/// The system Mail composer, filled in from `FeedbackMail`.
private struct MailComposer: UIViewControllerRepresentable {
    let mail: FeedbackMail
    let onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([mail.recipient])
        controller.setSubject(mail.subject)
        controller.setMessageBody(mail.body, isHTML: false)
        return controller
    }

    func updateUIViewController(_ controller: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func mailComposeController(
            _ controller: MFMailComposeViewController,
            didFinishWith result: MFMailComposeResult, error: Error?
        ) {
            onFinish()
        }
    }
}
#endif
