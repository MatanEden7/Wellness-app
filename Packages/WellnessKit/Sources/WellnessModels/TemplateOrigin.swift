import Foundation

public enum TemplateOrigin: String, Codable, Sendable, CaseIterable {
    case builtin, generated, user
    /// A meal-template row that holds a recipe's ingredients (L11), never shown
    /// as a meal template. Older builds read it as `.user`.
    case recipe

    public static func fromKey(_ raw: String?) -> TemplateOrigin {
        raw.flatMap(TemplateOrigin.init(rawValue:)) ?? .user
    }
}
