import SwiftUI
import QuickLook

// Карточка пользователя в модерации: проверка бизнеса, галочка бренда, витрина на проверке, тариф —
// как блоки adm-biz сайта (admin-users.js). Решения — теми же запросами.
struct AdminUserTrust: View {
    let d: AdminUserData
    let reload: () async -> Void
    @Binding var ask: ReasonAsk?
    @EnvironmentObject private var nav: Nav
    @Environment(\.openURL) private var openURL
    @State private var checking: AdminChecks?
    @State private var doc: URL?

    private var u: AdminUser { d.user }
    /// Почта и сайт компании подтверждены (без этого сервер галочку не выдаст); проверка может быть выключена.
    private var companyOk: Bool { AppState.shared.config?.companyCheck == false || (u.company?.emailOk == true && u.company?.domainOk == true) }
    private let egrul = URL(string: "https://egrul.nalog.ru/index.html")!

    var body: some View {
        VStack(spacing: 12) {
            if let b = u.business { business(b) }
            if let t = u.trademark { trademark(t) }
            if let r = u.shopReview { AdminShopReview(uid: u.id, r: r, reload: reload, ask: $ask) }
            if let p = u.plan { plan(p) }
        }
        .sheet(item: $checking) { c in AdminChecksSheet(c: c) { await reload() } }
        .quickLookPreview($doc)
    }

    // MARK: бизнес

    private func business(_ b: AdminUser.Business) -> some View {
        let state = ["pending": "ждёт проверки", "verified": "подтверждён", "rejected": "отклонён"][b.status] ?? b.status
        return AdminTrustCard(title: b.name, state: state, tone: b.status == "verified" ? T.good : b.status == "rejected" ? T.danger : T.warn) {
            AdminFacts(items: [("ИНН", b.inn), (b.kind == "ip" ? "ОГРНИП" : "ОГРН", b.ogrn ?? "—"), ("Отправлено", Fmt.dayTime(b.at))])
            if let n = b.note, !n.isEmpty { Text("Причина отказа: \(n)").font(.on(14)).foregroundStyle(T.muted) }
            FlowLayout(spacing: 8) {
                AdminSmallButton(title: "Проверить в ЕГРЮЛ/ЕГРИП", icon: "magnifyingglass") { openURL(egrul) }
                if b.status == "pending" {
                    AdminSmallButton(title: "Проверить и подтвердить", kind: .accent) {
                        checking = AdminChecks(title: "Подтвердить «\(b.name)»", text: "ИНН \(b.inn), \(b.kind == "ip" ? "ОГРНИП" : "ОГРН") \(b.ogrn ?? "—"). Откройте выписку ФНС и отметьте каждый пункт — только после того, как сами проверили.",
                                               list: u.bizChecks ?? [:], link: egrul, url: "/api/admin/users/\(u.id)/business", button: "Подтвердить", done: "Бизнес подтверждён — продавец получил уведомление")
                    }
                }
                if b.status != "rejected" {
                    AdminSmallButton(title: b.status == "verified" ? "Снять подтверждение" : "Отказать", kind: .line) {
                        ask = ReasonAsk(title: "Отказать в подтверждении", hint: "Причину увидит пользователь — он сможет исправить данные и отправить заявку снова.",
                                        url: "/api/admin/users/\(u.id)/business", ok: "Отказать",
                                        reasons: ["ИНН не найден в ЕГРЮЛ/ЕГРИП", "Название не совпадает с выпиской", "ИП или организация прекратили деятельность", "ОГРН не совпадает с ИНН"],
                                        placeholder: "Что не так — для пользователя", extra: ["decision": .string("reject")])
                    }
                }
            }
            Text("Найдите ИНН в выписке ФНС и сверьте название, ОГРН(ИП) и что организация или ИП действуют.").font(.on(13)).foregroundStyle(T.muted)
        }
    }

    // MARK: галочка бренда

    private func trademark(_ t: AdminUser.Trademark) -> some View {
        let state = t.live == true ? "галочка выдана" : t.status == "pending" ? "на проверке" : t.status == "rejected" ? "нужно исправить" : "срок истёк"
        let r = u.tmReview
        let owner = u.business.map { "\($0.name), ИНН \($0.inn)" + ($0.status != "verified" ? " (ИНН ещё не подтверждён)" : "") } ?? "—"
        return AdminTrustCard(title: "Галочка бренда: «\(t.name)»", state: state, tone: t.live == true ? T.good : t.status == "pending" ? T.warn : T.danger) {
            AdminFacts(items: [("Свидетельство", "№ \(t.number)"), ("Действует до", Fmt.day(t.until)), ("Код заявки", r?.code ?? "—"), ("Правообладатель должен быть", owner)])
            if let r, !(r.sameNumber.isEmpty && r.sameInn.isEmpty) {
                AdminBanner(title: "Совпадения с другими аккаунтами.",
                            text: (r.sameNumber.map { "Знак № \(t.number) — \($0.name)." } + r.sameInn.map { "ИНН — \($0.name)." }).joined(separator: " ")
                                + " Проверьте, не попытка ли это выдать себя за чужой бизнес.")
            }
            if let docs = r?.docs, !docs.isEmpty {
                VStack(spacing: 8) { ForEach(docs) { x in docRow(x) } }
            } else {
                Text("Документов нет.").font(.on(14)).foregroundStyle(T.muted)
            }
            if let n = t.note, !n.isEmpty { Text("Что нужно исправить: \(n)").font(.on(14)).foregroundStyle(T.muted) }
            FlowLayout(spacing: 8) {
                if let f = r?.fips, let url = URL(string: f) { AdminSmallButton(title: "Реестр Роспатента", icon: "magnifyingglass") { openURL(url) } }
                AdminSmallButton(title: "ЕГРЮЛ/ЕГРИП", icon: "magnifyingglass") { openURL(egrul) }
                if t.status == "pending" {
                    AdminSmallButton(title: "Проверить и выдать галочку", kind: .accent, disabled: u.business?.status != "verified" || !companyOk) {
                        checking = AdminChecks(title: "Выдать галочку «\(t.name)»", text: "Свидетельство № \(t.number), код заявки \(r?.code ?? "—"). Отметьте каждый пункт — только после того, как сами проверили.",
                                               list: r?.checks ?? [:], until: t.until.map { Date(timeIntervalSince1970: $0 / 1000) } ?? Date(), url: "/api/admin/users/\(u.id)/trademark",
                                               button: "Выдать галочку", done: "Галочка выдана — продавец получил уведомление")
                    }
                }
                if t.status != "rejected" {
                    AdminSmallButton(title: t.live == true ? "Снять галочку" : "Вернуть на исправление", kind: .line) {
                        ask = ReasonAsk(title: t.live == true ? "Снять галочку бренда" : "Вернуть заявку на исправление",
                                        hint: "Причину увидит пользователь — он сможет исправить данные и документы и отправить заявку снова.",
                                        url: "/api/admin/users/\(u.id)/trademark", ok: t.live == true ? "Снять" : "Вернуть",
                                        reasons: ["Номер не найден в реестре Роспатента", "Правообладатель — другая компания", "Регистрация прекращена или срок истёк",
                                                  "Нет кода заявки в письме или письмо подписал не руководитель", "Документ нечитаемый или не целиком", "Вы лицензиат, а не правообладатель"],
                                        placeholder: "Что не так — для пользователя", extra: ["decision": .string("reject")])
                    }
                }
            }
            if u.business?.status != "verified" && t.status == "pending" {
                Text("Сначала подтвердите ИНН — потом можно выдать галочку.").font(.on(13)).foregroundStyle(T.muted)
            } else if !companyOk && t.status == "pending" {
                Text("Компания ещё не подтвердила \(u.company?.emailOk == true ? "сайт" : "почту и сайт") — галочку пока не выдать.").font(.on(13)).foregroundStyle(T.muted)
            }
        }
    }

    private func docRow(_ x: AdminUser.TmReview.Doc) -> some View {
        HStack(spacing: 12) {
            ToneTile(icon: x.mime == "application/pdf" ? "doc.text.fill" : "photo.fill", tone: .gray, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(x.kindName ?? "Документ").font(.on(14.5, .semibold)).foregroundStyle(T.text)
                Text("\(x.name ?? "файл") · \(Fmt.dayTime(x.at))").font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
            }
            Spacer(minLength: 8)
            AdminSmallButton(title: "Открыть") { Task { await open(x) } }
        }
    }

    /// Документ заявки — скачать с сервера (нужен вход модератора) и показать.
    private func open(_ x: AdminUser.TmReview.Doc) async {
        do {
            let data = try await API.shared.data("/api/admin/verify-docs/\(x.id)")
            let ext = x.mime == "application/pdf" ? "pdf" : x.mime == "image/png" ? "png" : "jpg"
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("doc-\(x.id).\(ext)")
            try data.write(to: url, options: .atomic)
            doc = url
        } catch { if !error.isCancellation { AppState.shared.show(error.userMessage("Не получилось открыть документ"), bad: true) } }
    }

    // MARK: тариф и реклама

    private func plan(_ p: AdminUser.Plan) -> some View {
        AdminTrustCard(title: "\(p.trial == true ? "Пробный" : "Тариф") «\(p.name)»", state: "до \(Fmt.day(p.until))", tone: T.good) {
            if let s = u.shop, (s.about?.isEmpty == false || s.cover != nil || s.site?.isEmpty == false) {
                let about = s.about.map { "«\($0.count > 140 ? String($0.prefix(140)) + "…" : $0)»" } ?? "без описания"
                Text("Витрина: \(about)\(s.site.map { " · \($0)" } ?? "")").font(.on(14)).foregroundStyle(T.muted)
                FlowLayout(spacing: 8) {
                    AdminSmallButton(title: "Витрина", icon: "storefront") { nav.push(.user(u.id)) }
                    AdminSmallButton(title: "Очистить витрину", kind: .line) {
                        ask = ReasonAsk(title: "Очистить витрину", hint: "Уберём описание, обложку, часы, адрес и сайт. Тариф продолжит действовать. Причину увидит продавец.",
                                        url: "/api/admin/users/\(u.id)/shop/clear", ok: "Очистить",
                                        reasons: ["Контакты и мессенджеры в описании", "Оскорбительное или недостоверное содержание", "Ссылка на подозрительный сайт", "Чужое фото на обложке"],
                                        placeholder: "Что не так — для продавца")
                    }
                }
            } else {
                Text("Витрина не заполнена.").font(.on(14)).foregroundStyle(T.muted)
            }
        }
    }
}

/// Что проверить перед подтверждением: пункты, ссылка на реестр, срок (у галочки бренда).
struct AdminChecks: Identifiable {
    let id = UUID()
    let title: String
    let text: String
    let list: [String: String]
    var link: URL? = nil
    var until: Date? = nil
    let url: String
    let button: String
    let done: String
}

/// Окно проверки (бизнес, галочка бренда): кнопка включается, когда отмечен каждый пункт, — сервер проверит то же.
struct AdminChecksSheet: View {
    let c: AdminChecks
    let after: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var checked: Set<String> = []
    @State private var until = Date()
    @State private var busy = false

    var body: some View {
        let checks = c.list.sorted { $0.key < $1.key }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(c.title).font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Text(c.text).font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                if let link = c.link { Link(destination: link) { Label("Открыть ЕГРЮЛ/ЕГРИП", systemImage: "magnifyingglass") }.buttonStyle(TButton(kind: .soft, height: 40, full: false)) }
                VStack(spacing: 0) { ForEach(checks, id: \.key) { k, text in row(k, text) } }
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
                if c.until != nil {
                    DatePicker("Действует до (по реестру)", selection: $until, displayedComponents: .date)
                        .font(.on(14.5)).environment(\.locale, Locale(identifier: "ru_RU"))
                }
                Button { Task { await send(checks.map(\.key)) } } label: { if busy { ProgressView().tint(.white) } else { Text(c.button) } }
                    .buttonStyle(TButton(kind: .accent)).disabled(busy || checked.count < checks.count)
                Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft))
            }
            .padding(20)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onAppear { if let d = c.until { until = d } }
    }

    private func row(_ k: String, _ text: String) -> some View {
        Button { if checked.contains(k) { checked.remove(k) } else { checked.insert(k) }; Haptic.select() } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: checked.contains(k) ? "checkmark.square.fill" : "square").font(.system(size: 20)).foregroundStyle(checked.contains(k) ? T.accent : T.faint)
                Text(text).font(.on(14.5)).foregroundStyle(T.text).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(12).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(checked.contains(k) ? .isSelected : [])
    }

    private func send(_ keys: [String]) async {
        busy = true; defer { busy = false }
        var body: [String: JSONValue] = ["decision": .string("approve"),
                                         "checks": .object(Dictionary(uniqueKeysWithValues: keys.map { ($0, JSONValue.bool(checked.contains($0))) }))]
        if c.until != nil {
            let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
            body["until"] = .string(f.string(from: until))
        }
        await AdminAct.post(c.url, body, ok: c.done) { dismiss(); await after() }
    }
}
