import SwiftUI

// Репутация — как на сайте (reputation.js): карточка repCard, «Из чего уровень» (repWhy), ссылка «Как считается
// репутация» (страница «Сделки и репутация»), уровни для неё и карточка собеседника в переписке.

/// Карточка репутации: уровень за 12 месяцев, сделки / постоянные покупатели / ответ / жалобы, комплименты, вехи.
struct RepCard: View {
    let rep: Rep?

    private static let marks = ["first": "Первая сделка", "10": "10 сделок", "50": "50 сделок", "100": "100 сделок", "year": "Год без жалоб"]

    var body: some View {
        let r = rep
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                LevelCoin(level: r?.level ?? 0, size: 46)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r?.levelName ?? "Уровня пока нет").font(.on(18, .heavy)).foregroundStyle(T.text)
                    Text(r?.newbie == false ? "за 12 месяцев" : "появится после первых сделок").font(.on(13)).foregroundStyle(T.muted)
                }
                Spacer(minLength: 0)
                if r?.buyer == true {
                    Label("Надёжный покупатель", systemImage: "checkmark").font(.on(12, .bold)).foregroundStyle(T.good)
                        .padding(.horizontal, 9).padding(.vertical, 5).background(Capsule().fill(T.good.opacity(0.12)))
                }
            }
            if r?.newbie == false {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    fact("\(r?.deals ?? 0)", Fmt.plural(r?.deals ?? 0, "сделка", "сделки", "сделок"))
                    if let n = r?.regulars, n > 0 { fact("\(n)", Fmt.plural(n, "постоянный покупатель", "постоянных покупателя", "постоянных покупателей")) }
                    if let t = r?.replyText { fact(t, "ответ") }
                    fact("\(r?.complaints ?? 0)", Fmt.plural(r?.complaints ?? 0, "жалоба", "жалобы", "жалоб"), bad: (r?.complaints ?? 0) > 0)
                }
            }
            if let tags = r?.tags, !tags.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(tags, id: \.tag) { t in
                        (Text(t.tag + " ") + Text("\(t.n)").fontWeight(.heavy)).font(.on(13, .semibold)).foregroundStyle(T.accent)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(T.accentSoft))
                    }
                }
            }
            if let marks = r?.marks, !marks.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(marks, id: \.self) { m in
                        Label(Self.marks[m] ?? m, systemImage: "checkmark").font(.on(12.5, .semibold)).foregroundStyle(T.text2)
                            .padding(.horizontal, 10).padding(.vertical, 6).background(Capsule().fill(T.surface))
                    }
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    private func fact(_ value: String, _ label: String, bad: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.on(17, .heavy)).foregroundStyle(bad ? T.danger : T.text).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).font(.on(12)).foregroundStyle(T.muted).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
    }
}

/// Репутация продавца — как вкладка сайта: карточка, «Из чего уровень», «Как считается репутация».
struct ReputationPanel: View {
    let rep: Rep?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RepCard(rep: rep)
            RepWhy(rep: rep)
            RepHowLink()
        }
    }
}

/// «Из чего уровень»: задания текущего уровня с цифрами — одни для всех продавцов (repWhy сайта).
struct RepWhy: View {
    let rep: Rep?

    private static let titles = ["photo": ("Фото профиля", ""),
                                 "deals": ("Сделки", "Обе стороны подтвердили, товар продан"), "praise": ("Комплименты", "Оставили покупатели после сделок"),
                                 "age": ("На Торгане от 2 месяцев", ""), "clean": ("Подтверждённых жалоб нет", "Последние 3 месяца")]
    private static let replies = ["Отвечает в течение дня", "Отвечает за 1–3 часа", "Отвечает в течение часа"]
    private static func whyTitle(_ level: String?) -> String {
        guard let level else { return "Что нужно для уровня «Надёжный»" }
        return "Из чего уровень «\(level)»"
    }

    var body: some View {
        if let r = rep, let why = r.why, !why.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.whyTitle(r.levelName)).font(.on(18, .heavy)).foregroundStyle(T.text)
                Text("Всё по фактам за 12 месяцев — так же для всех продавцов").font(.on(13.5)).foregroundStyle(T.muted).padding(.top, 3).padding(.bottom, 6)
                ForEach(Array(why.enumerated()), id: \.offset) { i, t in
                    row(r, t).overlay(alignment: .bottom) { if i < why.count - 1 { T.line.frame(height: 1) } }
                }
                if let n = r.regulars, n > 0 {
                    HStack(alignment: .top, spacing: 9) {
                        Image(systemName: "arrow.2.squarepath").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.accent)
                        (Text("\(n) \(Fmt.plural(n, "покупатель вернулся", "покупателя вернулись", "покупателей вернулись"))").bold()
                         + Text(" за второй покупкой — повторные покупки тоже в счёт"))
                            .font(.on(13)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 13).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.accentSoft))
                    .padding(.top, 10)
                }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        }
    }

    private func row(_ r: Rep, _ t: RepStep) -> some View {
        let lvl = max(1, min(3, r.level ?? 1))
        let (title, sub) = t.key == "reply" ? (Self.replies[lvl - 1], "По собеседникам с подтверждённым телефоном") : (Self.titles[t.key] ?? (t.text, ""))
        let have = t.key == "deals" ? r.deals : t.key == "praise" ? r.praise : nil
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(T.good)
                .frame(width: 26, height: 26).background(Circle().fill(T.goodSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.on(15, .semibold)).foregroundStyle(T.text)
                if !sub.isEmpty { Text(sub).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.top, 3)
            Spacer(minLength: 6)
            if let have, let need = t.need {
                (Text("\(have)").font(.on(14, .bold)).foregroundColor(T.text) + Text(" из \(need)").font(.on(14)).foregroundColor(T.muted)).padding(.top, 3)
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

/// «Как считается репутация» — статья «Сделки и репутация» (/page/deals).
struct RepHowLink: View {
    @EnvironmentObject private var nav: Nav

    var body: some View {
        Button { nav.push(.page("deals")) } label: {
            HStack(spacing: 12) {
                Image(systemName: "info").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Circle().fill(T.accentFill))
                Text("Как считается репутация").font(.on(15.5, .bold)).foregroundStyle(T.text)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
        }
        .buttonStyle(.plain)
    }
}

/// Уровни: четыре и что нужно для каждого (repLevels сайта); текущий — синим. Для статьи «Сделки и репутация».
struct RepHow: View {
    let level: Int

    private static let steps = [("Надёжный", "фото профиля · 5 сделок · 3 комплимента · ответ в течение дня"),
                                ("Опытный", "30 сделок · 15 комплиментов · ответ за 1–3 ч · 2 месяца на Торгане"),
                                ("Мастер Торганы", "100 сделок · 50 комплиментов · ответ за час · 3 месяца без жалоб")]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsGroup(title: "Уровни") {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 12) {
                        LevelCoin(level: i + 1, size: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.0).font(.on(15, .bold)).foregroundStyle(i + 1 == level ? T.accent : T.text)
                            Text(s.1).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 10)
                }
            }
            Text("Уровень считается по сделкам за 12 месяцев: комплименты покупателей, скорость ответа и подтверждённые жалобы.")
                .font(.on(12.5)).foregroundStyle(T.muted).padding(.horizontal, 4)
        }
    }
}

/// Переписка: нажали на имя (решение 27.11) — карточка собеседника: уровень за 12 месяцев, «Телефон подтверждён»,
/// сделки / ответ / жалобы, комплименты, напоминание о безопасности и «Профиль и все объявления».
struct ChatRepSheet: View {
    let person: Person
    /// Я — покупатель (подсказка о безопасности — для покупателя или для продавца).
    let buyer: Bool
    let openProfile: () -> Void
    @State private var user: PublicUser?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Avatar(name: person.name, url: person.avatar, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(person.name).font(.on(19, .heavy)).foregroundStyle(T.text).lineLimit(1)
                        if user?.badges?.phone == true {
                            Pill(icon: "checkmark", text: "Телефон подтверждён", tint: T.good, fill: AnyShapeStyle(T.goodSoft), iconFill: AnyShapeStyle(T.good))
                        }
                    }
                }
                if let user {
                    RepCard(rep: user.rep)
                } else if failed {
                    Text("Не удалось загрузить репутацию").font(.on(14)).foregroundStyle(T.muted)
                } else {
                    LoadingView()
                }
                Label(buyer ? "Не переходите в мессенджеры и не вносите предоплату — общайтесь здесь."
                            : "Не называйте коды из СМС и не переходите по ссылкам «для получения оплаты».", systemImage: "shield.fill")
                    .font(.on(13.5)).foregroundStyle(T.text2)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
                Button(action: openProfile) {
                    HStack(spacing: 4) {
                        Text("Профиль и все объявления").font(.on(15.5, .semibold))
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(T.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(T.bg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            do { user = try await API.shared.get("/api/users/\(person.id)", as: UserResponse.self).user }
            catch is CancellationError {}
            catch { failed = true }
        }
    }
}
