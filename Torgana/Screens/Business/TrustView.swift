import SwiftUI

// «Для бизнеса» → доверие: статус продавца — тот же экран, что в настройках, с галочкой бренда.
struct TrustView: View {
    static func status(of b: BizCheck?) -> RowStatus {
        switch b?.status {
        case "verified": return RowStatus(text: "Готово", tone: .ok)
        case "pending": return RowStatus(text: "На проверке", tone: .wait)
        case "rejected": return RowStatus(text: "Исправить", tone: .bad)
        default: return RowStatus(text: "Не начато", tone: .off)
        }
    }

    var body: some View { StatusSettings() }
}
