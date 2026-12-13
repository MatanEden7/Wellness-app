import Testing
import Foundation
@testable import WellnessUI

@Suite("Legal documents")
struct LegalDocumentTests {
    @Test("both documents ship in the bundle, in Hebrew, with every placeholder filled", arguments: [LegalDocument.privacy, .accessibility])
    func documentsLoad(document: LegalDocument) {
        let text = document.text()
        #expect(text.hasPrefix("# "))
        #expect(text.unicodeScalars.contains { (0x05D0...0x05EA).contains($0.value) })
        #expect(!text.contains("{{"), "an unknown placeholder is left")
        #expect(text.contains(LegalInfo.contactEmail))
        #expect(text.contains(LegalInfo.updated))
    }

    @Test("the privacy policy names every Apple Health type the app reads and writes")
    func privacyNamesHealthTypes() {
        let text = LegalDocument.privacy.text()
        for word in ["צעדים", "קלוריות פעילות", "דקות פעילות", "דופק במנוחה", "משקל", "שינה", "אימונים"] {
            #expect(text.contains(word), "missing \(word)")
        }
    }

    @Test("the privacy policy discloses the barcode lookup: only the number, to Open Food Facts, camera image kept nowhere")
    func privacyDisclosesBarcodeLookup() {
        let text = LegalDocument.privacy.text()
        for phrase in ["סריקת ברקוד", "מספר הברקוד בלבד", "Open Food Facts", "התמונה לא נשמרת ולא נשלחת"] {
            #expect(text.contains(phrase), "missing \(phrase)")
        }
    }

    @Test("the privacy policy discloses the online name search: only the search text, only after the tap")
    func privacyDisclosesNameSearch() {
        let text = LegalDocument.privacy.text()
        for phrase in ["חיפוש מוצר ברשת", "טקסט החיפוש בלבד", "חיפוש מוצרים נוספים ברשת", "ושום דבר לא נשלח בזמן ההקלדה"] {
            #expect(text.contains(phrase), "missing \(phrase)")
        }
    }
}
