import SwiftUI

/// Подтверждение от самой компании (сайт 1.109.0, lib/company-verify.js; холст 17.12): рабочая почта на домене компании —
/// код подтверждается сам на шестой цифре → на кого оформлен домен (проверяет сервер) → если владелец скрыт — TXT-запись
/// в настройках домена (экран спрашивает сам раз в 20 секунд). Нужна для галочки бренда.
struct CompanyState: Decodable, Equatable {
    struct Whois: Decodable, Equatable { let org: String?; let match: Bool? }
    let step: String
    let email: String?
    let emailOk: Bool?
    let domain: String?
    let whois: Whois?
    let dnsOk: Bool?
    let record: String?
    let domainOk: Bool?
}
private struct CompanyBox: Decodable { let company: CompanyState }

struct CompanyVerifyView: View {
    @EnvironmentObject private var app: AppState
    @State private var c: CompanyState?
    @State private var email = ""
    @State private var code = ""
    @State private var busy = false
    @FocusState private var codeFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Подтверждение компании").font(.on(17, .bold)).foregroundStyle(T.text)
                Spacer()
                if c?.step == "done" { Text("Подтверждено").font(.on(12.5, .bold)).foregroundStyle(T.good).padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(T.goodSoft)) }
            }
            if let c {
                steps(c)
                if c.step == "email" || c.step == "code" { mailStep(c) }
                if c.emailOk == true { fact(ok: true, icon: "checkmark", title: "Почта подтверждена", text: "Код с \(c.email ?? "") введён верно.") }
                if c.whois?.match == true { fact(ok: true, icon: "globe", title: "Домен оформлен на вашу компанию", text: "В реестре доменов владелец \(c.domain ?? "") — «\(c.whois?.org ?? "")».") }
                if c.dnsOk == true { fact(ok: true, icon: "globe", title: "Сайт подтверждён записью в домене", text: "\(c.domain ?? ""). Запись можно удалить.") }
                if c.step == "domain" { domainStep(c) }
            } else { ProgressView().frame(maxWidth: .infinity) }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
        .task { await load() }
        .task(id: c?.step) {   // ждём запись в домене: сами, без кнопки
            guard c?.step == "domain" else { return }
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 20_000_000_000)
                if Task.isCancelled { return }
                let r: CompanyBox? = try? await API.shared.send("POST", "/api/me/company/check", body: [String: String]())
                if let r, r.company.domainOk == true {
                    c = r.company; Haptic.success(); app.show("Сайт подтверждён"); return
                }
            }
        }
    }

    private func steps(_ c: CompanyState) -> some View {
        let at = c.step == "email" || c.step == "code" ? 0 : c.step == "domain" ? 1 : 2
        return HStack(spacing: 8) {
            ForEach(Array(["Почта", "Домен", "Готово"].enumerated()), id: \.offset) { i, s in
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(i <= at ? T.accentFill : T.line).frame(height: 4)
                    Text(i < at ? "✓ \(s)" : s).font(.on(12, i == at ? .bold : .medium)).foregroundStyle(i == at ? T.text : T.muted)
                }
            }
        }
    }

    private func mailStep(_ c: CompanyState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Пришлём код на рабочую почту на домене вашего сайта — так мы убедимся, что заявку подаёт сама компания. Бесплатные ящики (mail.ru, gmail, yandex) не подходят.")
                .font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            TextField("info@ваш-сайт.ru", text: $email).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.emailAddress).modifier(InputBox())
            Button { Task { await send() } } label: { Text(c.step == "code" ? "Отправить код ещё раз" : "Отправить код") }
                .buttonStyle(TButton(kind: c.step == "code" ? .soft : .dark, height: 46)).disabled(busy || email.isEmpty)
            if c.step == "code" {
                Text("Код отправлен на \(c.email ?? "") — действует 15 минут. Подтвердится сам, как только введёте последнюю цифру.")
                    .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                TextField("6 цифр", text: $code).keyboardType(.numberPad).textContentType(.oneTimeCode).font(.on(24, .heavy)).multilineTextAlignment(.center)
                    .focused($codeFocus).modifier(InputBox())
                    .onChange(of: code) { _, v in
                        let d = String(v.filter(\.isNumber).prefix(6))
                        if d != v { code = d }
                        if d.count == 6 { Task { await confirm(d) } }
                    }
            }
        }
    }

    private func domainStep(_ c: CompanyState) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            fact(ok: false, icon: "globe", title: (c.whois?.org ?? "").isEmpty ? "Владелец домена скрыт" : "Домен оформлен на «\(c.whois?.org ?? "")»",
                 text: "Покажите, что сайт ваш: добавьте одну запись в настройках домена — после подтверждения её можно удалить.")
            HStack(spacing: 10) {
                Text("TXT").font(.on(12.5, .bold)).foregroundStyle(T.muted)
                Text(c.record ?? "").font(.system(size: 13.5, design: .monospaced)).foregroundStyle(T.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                Button { UIPasteboard.general.string = c.record; Haptic.tap(); app.show("Скопировано") } label: { Image(systemName: "doc.on.doc").font(.system(size: 16, weight: .semibold)) }
                    .foregroundStyle(T.accent).buttonStyle(.plain).accessibilityLabel("Скопировать запись")
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
            Text("Добавьте TXT-запись для \(c.domain ?? "") у регистратора (REG.RU, Timeweb, Beget…). Обычно появляется за 5–30 минут — проверяем сами, нажимать ничего не нужно.")
                .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func fact(ok: Bool, icon: String, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(ok ? T.good : T.warn)
                .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(T.raised))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.on(14.5, .bold)).foregroundStyle(ok ? T.good : T.warn)
                Text(text).font(.on(13)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(ok ? T.goodSoft : T.warnSoft))
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        if let r = try? await API.shared.get("/api/me/company", as: CompanyBox.self) { c = r.company; if email.isEmpty { email = r.company.email ?? "" } }
    }
    private func send() async {
        busy = true; defer { busy = false }
        do {
            let r: CompanyBox = try await API.shared.send("POST", "/api/me/company/email", body: ["email": email])
            c = r.company; code = ""; codeFocus = true
            app.show("Код отправлен")
        } catch { app.fail(error) }
    }
    private func confirm(_ d: String) async {
        do {
            let r: CompanyBox = try await API.shared.send("POST", "/api/me/company/code", body: ["code": d])
            c = r.company; Haptic.success(); app.show("Почта подтверждена")
        } catch { code = ""; app.fail(error) }
    }
}
