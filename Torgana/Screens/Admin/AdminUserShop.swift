import SwiftUI

/// Витрина магазина на проверке (admin-shop.js сайта): было → стало по каждому полю; «Одобрить» — покупатели увидят,
/// «Вернуть» — с причиной для продавца. 25.12: раньше проверить витрину можно было только на сайте.
struct AdminShopReview: View {
    let uid: Int
    let r: AdminUser.ShopReview
    let reload: () async -> Void
    @Binding var ask: ReasonAsk?
    @State private var busy = false

    private var url: String { "/api/admin/users/\(uid)/shop/review" }

    var body: some View {
        let pending = r.status == "pending"
        AdminTrustCard(title: "Витрина: изменения", state: pending ? "на проверке" : "возвращена", tone: pending ? T.warn : T.danger) {
            Text("Отправлено \(Fmt.dayTime(r.at)). Покупатели видят прежнюю витрину, пока вы не одобрите. Проверьте ссылки, телефоны и адреса — нет ли перевода в мессенджеры, предоплаты по ссылке или чужого бренда.")
                .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            ForEach(r.diff, id: \.key) { x in
                VStack(alignment: .leading, spacing: 6) {
                    Text(x.label).font(.on(14, .bold)).foregroundStyle(T.text)
                    value(x, x.was, "Было", T.muted)
                    value(x, x.now, "Стало", T.text)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
            }
            if let n = r.note, !n.isEmpty { Text("Причина возврата: \(n)").font(.on(14)).foregroundStyle(T.muted) }
            if pending {
                FlowLayout(spacing: 8) {
                    AdminSmallButton(title: "Одобрить витрину", kind: .accent, disabled: busy) {
                        busy = true
                        Task { await AdminAct.post(url, ["decision": .string("approve")], ok: "Витрина одобрена — продавец получил уведомление") { await reload() }; busy = false }
                    }
                    AdminSmallButton(title: "Вернуть на исправление", kind: .line) {
                        ask = ReasonAsk(title: "Вернуть витрину на исправление", hint: "Причину увидит продавец. Покупатели так и будут видеть прежнюю витрину.", url: url, ok: "Вернуть",
                                        reasons: ["Ссылка ведёт на сторонний сайт оплаты или мессенджер", "В описании телефоны или просьба писать вне Торганы",
                                                  "Обложка не подходит: чужой бренд, реклама, текст", "Описание вводит покупателей в заблуждение", "Адрес или часы работы не похожи на настоящие"],
                                        placeholder: "Что исправить — для продавца", extra: ["decision": .string("reject")])
                    }
                }
            }
        }
    }

    @ViewBuilder private func value(_ x: AdminUser.ShopReview.Diff, _ v: String?, _ label: String, _ tone: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.on(12)).foregroundStyle(T.muted)
            if let v, !v.isEmpty {
                if x.key == "cover" {
                    RemoteImage(url: API.shared.media(v)).frame(maxWidth: .infinity).frame(height: 96).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else if x.key == "site", let link = URL(string: v) {
                    Link(v, destination: link).font(.on(14)).tint(T.accent)
                } else {
                    Text(v).font(.on(14)).foregroundStyle(tone).fixedSize(horizontal: false, vertical: true)
                }
            } else { Text("пусто").font(.on(14)).foregroundStyle(T.muted) }
        }
    }
}
