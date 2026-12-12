import SwiftUI

/// Who runs the app and where the legal pages live. The same values fill the
/// placeholders in `Resources/Legal/*.md` here and in the published web pages
/// (`tools/build_legal_site.py` reads this file). Fill them before release.
public enum LegalInfo {
    public static let appName = "WellnessX"
    public static let ownerName = "[שם האחראי]"
    public static let contactEmail = "[כתובת דוא\"ל]"
    /// The date printed as "last updated" in both documents.
    public static let updated = "12.12.2026"
    /// The published pages, once they exist; the in-app copy is shown either way.
    public static let privacyURL: URL? = nil
    public static let accessibilityURL: URL? = nil

    /// True once the placeholders above were replaced (a release check).
    public static var isFilledIn: Bool {
        !ownerName.hasPrefix("[") && !contactEmail.hasPrefix("[")
    }
}

/// A legal document bundled with the app, so it reads the same offline as on the web.
public enum LegalDocument: String, Sendable {
    case privacy, accessibility

    /// The document's lines with the placeholders filled in.
    public func text() -> String {
        let bundle = Bundle.module
        guard let url = bundle.url(forResource: rawValue + ".he", withExtension: "md", subdirectory: "Legal")
                ?? bundle.url(forResource: rawValue + ".he", withExtension: "md"),
              let raw = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        return raw
            .replacingOccurrences(of: "{{APP_NAME}}", with: LegalInfo.appName)
            .replacingOccurrences(of: "{{OWNER_NAME}}", with: LegalInfo.ownerName)
            .replacingOccurrences(of: "{{CONTACT_EMAIL}}", with: LegalInfo.contactEmail)
            .replacingOccurrences(of: "{{UPDATED}}", with: LegalInfo.updated)
    }

    var webURL: URL? {
        switch self {
        case .privacy: LegalInfo.privacyURL
        case .accessibility: LegalInfo.accessibilityURL
        }
    }
}

/// Renders a bundled document: `#` is the title, `##` a heading, `- ` a bullet,
/// anything else a paragraph; `**bold**` inline.
struct LegalDocumentScreen: View {
    let document: LegalDocument

    private enum Block: Hashable { case heading(String), bullet(String), paragraph(String) }

    var body: some View {
        let lines = document.text().components(separatedBy: .newlines)
        let title = lines.first { $0.hasPrefix("# ") }.map { String($0.dropFirst(2)) } ?? ""
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(blocks(lines).enumerated()), id: \.offset) { _, block in
                    switch block {
                    case .heading(let t):
                        Text(t).font(.headline).padding(.top, 8)
                            .accessibilityAddTraits(.isHeader)
                    case .bullet(let t):
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: "•").accessibilityHidden(true)
                            Text(inline(t))
                        }
                    case .paragraph(let t):
                        Text(inline(t))
                    }
                }
                if let url = document.webURL {
                    Link(destination: url) {
                        Label(String(localized: "legalOpenOnWeb", bundle: .module), systemImage: "safari")
                    }
                    .padding(.top, 12)
                }
            }
            .font(.body)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .navigationTitle(title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func blocks(_ lines: [String]) -> [Block] {
        lines.compactMap { line in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.isEmpty || t.hasPrefix("# ") { return nil }
            if t.hasPrefix("## ") { return .heading(String(t.dropFirst(3))) }
            if t.hasPrefix("- ") { return .bullet(String(t.dropFirst(2))) }
            return .paragraph(t)
        }
    }

    private func inline(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s)) ?? AttributedString(s)
    }
}
