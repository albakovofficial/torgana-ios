import SwiftUI

// В Торгане ли человек и когда был (presence.js сайта, 28.12) — видит только модератор: поддержка, чаты, «Люди», карточка.

struct AdminSeen: Decodable, Hashable {
    let at: Double
    let online: Bool
    let app: Bool?

    init(at: Double, online: Bool, app: Bool?) { self.at = at; self.online = online; self.app = app }
    init?(_ j: JSONValue?) {
        guard let at = j?["at"].double else { return nil }
        self.init(at: at, online: j?["online"].b == true, app: j?["app"].b == true)
    }

    private var last: String {
        let m = Int((Date().timeIntervalSince1970 * 1000 - at) / 60000)
        return m < 60 ? "\(max(2, m)) мин назад" : Fmt.dayTime(at)
    }
    /// «в сети» · «был(а) 5 мин назад» · «ещё не заходил(а)».
    static func text(_ s: AdminSeen?) -> String { s.map { $0.online ? "в сети" : "был(а) \($0.last)" } ?? "ещё не заходил(а)" }
    /// Для карточки: «сейчас, в приложении» · «вчера в 14:20, на сайте».
    static func full(_ s: AdminSeen?) -> String { s.map { "\($0.online ? "сейчас" : $0.last), \($0.app == true ? "в приложении" : "на сайте")" } ?? "ещё не заходил(а)" }
}

/// Аватарка с зелёной точкой, если человек сейчас здесь.
struct AdminAvatar: View {
    let name: String
    let url: String?
    var size: CGFloat = 44
    var seen: AdminSeen?
    var body: some View {
        Avatar(name: name, url: url, size: size)
            .overlay(alignment: .bottomTrailing) {
                if seen?.online == true {
                    Circle().fill(T.good).frame(width: max(11, size * 0.26), height: max(11, size * 0.26))
                        .overlay(Circle().strokeBorder(T.card, lineWidth: 2))
                        .accessibilityLabel("В сети")
                }
            }
    }
}
