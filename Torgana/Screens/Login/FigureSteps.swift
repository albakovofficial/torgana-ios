import SwiftUI

// Шаги карточки с фигурой: вход и регистрация, «Забыли пароль?», новый пароль, смена пароля, код из профиля.
// Тексты — те же, что на сайте (authflow.js, forgot.js, authsheet.js).

/// Введённое на прошлых шагах.
@MainActor
final class FigureDraft {
    var name = ""
    var email = ""
    var password = ""
    var token = ""
    var until = Date()
    var post = false     // пришёл разместить объявление
    var known = false    // при регистрации ввёл почту, на которую аккаунт уже есть
}

@MainActor
enum FigureSteps {
    private struct AuthResult: Decodable { let needCode: Bool?; let email: String?; var wait: Int?; var exists: Bool? }
    private struct FinishBody: Encodable { var ticket: String?; var email: String?; let name: String; let password: String; let consent: Bool; let `public`: Bool; let src: String }

    private static func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespaces) }
    private static func wait(_ r: JSONValue, _ gap: Int) -> Date { Date().addingTimeInterval(Double(r["wait"]?.int ?? gap)) }

    // MARK: - Вход и регистрация

    static func auth(register: Bool, post: Bool = false) -> FigureModel {
        let d = FigureDraft()
        d.post = post
        #if DEBUG   // снимки CI: «/register#sheet-code» — шаг с кодом, «#sheet-desk» — ещё и чат с поддержкой, «#sheet-mail» — длинная почта, «#sheet-pass» — пароль и согласия
        let shot = UserDefaults.standard.string(forKey: "sheet") ?? ""
        if register, ["code", "desk", "mail", "pass"].contains(shot) {
            d.email = "anna.konstantinova.vladimirovna@mail.ru"; d.name = "Анна"; d.until = Date().addingTimeInterval(60)
            let m = FigureModel(start: ["mail": "upMail", "pass": "upPass"][shot] ?? "upCode") { auth($0, d) }
            if shot == "pass" { m.agreed = [.rules, .consent] }
            return m
        }
        #endif
        // Кнопка из письма-напоминания (/confirm?k=…): почта уже известна — сразу к коду, он в том же письме; код уже вводил — к имени.
        if let p = pending { d.email = p.email; d.name = p.name; d.token = p.ticket ?? ""; pending = nil; return FigureModel(start: d.token.isEmpty ? "upCode" : "upName") { auth($0, d) } }
        return FigureModel(start: register ? "upMail" : "inMail") { auth($0, d) }
    }

    private struct Pending: Decodable { let email: String; let name: String; let ticket: String? }
    private static var pending: Pending?
    /// Открыть ввод кода по ссылке из письма.
    static func resume(_ key: String) async {
        do {
            pending = try await API.shared.post("/api/auth/pending", ["k": key])
            AppState.shared.loginFull = .register
        } catch { AppState.shared.fail(error, "Ссылка устарела — начните регистрацию заново") }
    }

    private static func auth(_ id: String, _ d: FigureDraft) -> FigStep {
        switch id {
        case "inPass":
            return FigStep(id: id, fig: .lock, kind: .password, title: d.known ? "Аккаунт уже есть" : "Введите пароль", sub: d.email, change: true, label: "Пароль", content: .password, access: "auth-password",
                           user: d.email, note: .link("", "Забыли пароль?"), link: forgot, cta: "Войти", busy: "Проверяем пароль…", dots: (2, 2), prev: "inMail", initial: d.password,
                           valid: { !$0.isEmpty }, submit: { pass in
                d.password = ""
                do {
                    let r: AuthResult = try await API.shared.post("/api/auth/login", ["email": d.email, "password": pass])
                    return r.needCode == true ? toCode(r, "inCode", "Пароль верный", d) : .done(entered(false, post: d.post))
                } catch let e as APIError where e.status == 401 { throw wrongPassword(link: true) }
            })
        case "inCode":
            return code(id, title: "Подтвердите почту", d, dots: (3, 3), prev: "inMail", resend: resend(d), submit: { c in
                let _: JSONValue = try await API.shared.post("/api/auth/code", ["email": d.email, "code": c])
                return .done(entered(false, post: d.post))
            })
        // Регистрация (28.12, владелец: «сделаем как у других»): почта → код → имя → пароль. Аккаунт — только с верным кодом.
        case "upMail":
            return FigStep(id: id, fig: .mail, kind: .email, title: d.post ? "Создайте аккаунт" : "Создать аккаунт", sub: d.post ? "Полминуты — и сразу к объявлению" : "Пришлём код на вашу почту.", label: "Почта", content: .username, access: "auth-email",
                           note: .text("Почту никто не увидит"), cta: "Получить код", busy: "Отправляем код…", dots: (1, 4), seg: 1, initial: d.email,
                           valid: FigRules.looksLikeMail, submit: { mail in
                d.email = clean(mail).lowercased()
                d.token = ""
                let r: AuthResult = try await API.shared.post("/api/auth/start", ["email": d.email, "src": "ios"])
                d.known = r.exists == true
                if d.known { return .step("inPass", mid: "Осталось войти") }
                return r.needCode == true ? toCode(r, "upCode", "Код отправлен", d) : .step("upName", mid: "Почта свободна")   // письма выключены — код не нужен
            })
        case "upCode":
            return code(id, title: "Код подтверждения", d, dots: (2, 4), prev: "upMail", resend: resend(d), submit: { c in
                let r: JSONValue = try await API.shared.post("/api/auth/start/code", ["email": d.email, "code": c])
                d.token = r["ticket"]?.string ?? ""
                if d.name.isEmpty { d.name = r["name"]?.string ?? "" }
                return .step("upName", mid: "Почта подтверждена")
            })
        case "upName":
            return FigStep(id: id, fig: .user, kind: .text, title: "Как вас зовут?", sub: "Имя увидят покупатели и продавцы.", label: "Ваше имя", content: .givenName, access: "auth-name",
                           cta: "Продолжить", dots: (3, 4), prev: "upMail", low: -23, instant: true, initial: d.name, fill: true, valid: { clean($0).count > 1 }, submit: { d.name = clean($0); return .step("upPass") })
        case "upPass":
            return FigStep(id: id, fig: .lock, kind: .password, title: "Придумайте пароль", sub: "Он защитит ваш аккаунт.", label: "Пароль", content: .newPassword, access: "auth-password",
                           user: d.email, note: .rules, cta: "Создать аккаунт", busy: "Создаём аккаунт…", dots: (4, 4), prev: "upName", consent: true, shut: true,
                           valid: FigRules.strong, submit: { pass in
                let body = FinishBody(ticket: d.token.isEmpty ? nil : d.token, email: d.token.isEmpty ? d.email : nil, name: d.name, password: pass, consent: true, public: true, src: "ios")
                let _: JSONValue = try await API.shared.post(d.token.isEmpty ? "/api/auth/register" : "/api/auth/finish", body)
                return .done(entered(true, post: d.post))
            })
        default:
            return FigStep(id: "inMail", fig: .user, kind: .email, title: "С возвращением", sub: "Войдите в Торгану", label: "Почта", content: .username, access: "auth-email",
                           cta: "Продолжить", dots: (1, 2), seg: 0, low: -23, instant: true, initial: d.email, side: { d.password = $0 },
                           valid: FigRules.looksLikeMail, submit: { d.email = clean($0).lowercased(); d.known = false; return .step("inPass") })
        }
    }

    private static func resend(_ d: FigureDraft) -> @MainActor () async throws -> Date {
        { wait(try await API.shared.post("/api/auth/code/resend", ["email": d.email]), 60) }
    }

    private static func forgot() { AppState.shared.loginFull = nil; Nav.shared.push(.forgot) }

    private static func toCode(_ r: AuthResult, _ step: String, _ mid: String, _ d: FigureDraft) -> FigOutcome {
        if let e = r.email { d.email = e }
        d.until = Date().addingTimeInterval(Double(r.wait ?? 60))
        return .step(step, mid: mid)
    }

    private static func wrongPassword(link: Bool) -> FigRefusal {
        FigRefusal(title: "Неверный пароль", sub: "Проверьте раскладку и буквы.", note: "Не подошёл.", link: link ? "Забыли пароль?" : nil)
    }

    private static func entered(_ up: Bool, post: Bool = false) -> FigDone {
        FigDone(title: up ? "Аккаунт создан" : "Вы вошли", sub: post ? "Теперь — ваше объявление." : up ? "Добро пожаловать в Торгану." : "Рады видеть вас снова.",
                pill: up ? "Пароль сохранён" : "Вход выполнен", safe: up ? "Аккаунт защищён паролем" : "Вход защищён", then: enter)
    }

    /// Вошли: сессия — страницам сайта и в Связку ключей, профиль — родным экранам.
    private static func signedIn() async {
        Haptic.success()
        SessionStore.shared.adopt()
        await AppState.shared.refreshMe()
    }

    /// Открыть приложение: сессия — страницам сайта, профиль — с сервера. Профиль не пришёл (сеть моргнула) — ещё три попытки.
    private static func enter() async -> String? {
        let app = AppState.shared
        await app.withVeil(atLeast: 0.9) {
            await signedIn()
            var tries = 0
            while app.me == nil && tries < 3 {
                tries += 1
                try? await Task.sleep(for: .seconds(1))
                await app.refreshMe()
            }
        }
        guard app.me != nil else { return "Не открылось — проверьте интернет" }
        app.loginFull = nil
        return nil
    }

    private static func code(_ id: String, title: String, _ d: FigureDraft, dots: (Int, Int) = (0, 0), prev: String? = nil,
                             desk: (@MainActor () -> Void)? = nil, resend: @escaping @MainActor () async throws -> Date, submit: @escaping @MainActor (String) async throws -> FigOutcome) -> FigStep {
        FigStep(id: id, fig: .mail, kind: .code, title: title, sub: d.email, change: prev != nil, content: .oneTimeCode, access: "auth-code",
                note: .resend, cta: "Подтвердить", busy: "Проверяем код…", dots: dots, prev: prev, help: true, who: d.name, desk: desk, valid: { $0.count == 6 }, resend: resend,
                submit: { c in do { return try await submit(c) } catch { throw FigRefusal.code(error) } }, until: d.until)
    }

    // MARK: - «Забыли пароль?»

    static func forgotCard() -> FigureModel {
        let d = FigureDraft()
        d.email = AppState.shared.me?.email ?? ""
        let send: @MainActor () async throws -> Date = { wait(try await API.shared.post("/api/auth/forgot", ["email": d.email]), 30) }
        return FigureModel(start: "mail") { id in
            switch id {
            case "code":
                return code(id, title: "Введите код", d, dots: (2, 3), prev: "mail", resend: send, submit: { c in
                    let r: JSONValue = try await API.shared.post("/api/auth/forgot/code", ["email": d.email, "code": c])
                    d.token = r["token"]?.string ?? ""
                    return .step("pass", mid: "Код принят")
                })
            case "pass": return fresh(d, dots: (3, 3))
            default:
                return FigStep(id: "mail", fig: .key, kind: .email, title: "Забыли пароль?", sub: "Пришлём код для нового пароля.", label: "Почта аккаунта", content: .username,
                               access: "auth-email", note: .link("Вспомнили?", "Войти"), link: { AppState.shared.loginFull = .login }, cta: "Получить код", busy: "Отправляем код…",
                               dots: (1, 3), initial: d.email, valid: FigRules.looksLikeMail, submit: { d.email = clean($0).lowercased(); d.until = try await send(); return .step("code", mid: "Код отправлен") })
            }
        }
    }

    /// Ссылка из письма: сразу новый пароль.
    static func resetCard(token: String) -> FigureModel {
        let d = FigureDraft()
        d.token = token
        return FigureModel(start: "pass") { _ in fresh(d, dots: (0, 0)) }
    }

    private static func fresh(_ d: FigureDraft, dots: (Int, Int)) -> FigStep {
        FigStep(id: "pass", fig: .lock, kind: .password, title: "Новый пароль", sub: "Придумайте новый пароль.", label: "Новый пароль", content: .newPassword, access: "auth-password",
                user: d.email, note: .rules, cta: "Сохранить пароль", busy: "Сохраняем пароль…", dots: dots, shut: true, valid: FigRules.strong, submit: { pass in
            let _: JSONValue = try await API.shared.post("/api/auth/reset", ["token": d.token, "password": pass])
            return .done(FigDone(title: "Пароль изменён", sub: "На других устройствах войдите заново.", pill: "Новый пароль сохранён", safe: "Вы уже вошли в Торгану", then: {
                await AppState.shared.withVeil(atLeast: 0.9) { await signedIn() }
                Nav.shared.open(path: "/profile")
                return nil
            }))
        })
    }

    // MARK: - Окна поверх настроек

    /// Смена пароля: текущий (сразу проверяем) → новый; остальные устройства выходят из аккаунта.
    static func passwordCard(close: @escaping @MainActor () -> Void) -> FigureModel {
        let d = FigureDraft()
        d.email = AppState.shared.me?.email ?? ""
        return FigureModel(start: "now") { id in
            if id == "fresh" {
                return FigStep(id: id, fig: .lock, kind: .password, title: "Новый пароль", sub: "Придумайте новый пароль.", label: "Новый пароль", content: .newPassword, access: "auth-password",
                               user: d.email, note: .rules, cta: "Сменить пароль", busy: "Сохраняем пароль…", dots: (2, 2), shut: true, valid: FigRules.strong, submit: { pass in
                    let r: JSONValue = try await API.shared.post("/api/me/password", ["current": d.password, "password": pass])
                    let out = r["signedOut"]?.int ?? 0
                    return .done(FigDone(title: "Пароль изменён", sub: "На других устройствах войдите заново.", pill: "Новый пароль сохранён", safe: "Аккаунт защищён", then: {
                        close()
                        if out > 0 { AppState.shared.show("Вышли на других устройствах: \(out)") }
                        return nil
                    }))
                })
            }
            return FigStep(id: "now", fig: .lock, kind: .password, title: "Текущий пароль", sub: "Подтвердите, что это вы.", label: "Текущий пароль", content: .password, access: "auth-password",
                           user: d.email, note: .link("", "Забыли пароль?"), link: { close(); Nav.shared.push(.forgot) }, cta: "Продолжить", busy: "Проверяем пароль…", dots: (1, 2),
                           valid: { !$0.isEmpty }, submit: { pass in
                do { let _: JSONValue = try await API.shared.post("/api/me/password/check", ["current": pass]) } catch let e as APIError where e.status == 400 { throw wrongPassword(link: true) }
                d.password = pass
                return .step("fresh", mid: "Пароль верный")
            })
        }
    }

    /// Подтверждение почты из профиля: письмо с кодом уже отправлено.
    static func verifyCard(email: String, close: @escaping @MainActor () -> Void) -> FigureModel {
        let d = FigureDraft()
        d.email = email
        d.until = Date().addingTimeInterval(60)
        return FigureModel(start: "code") { _ in
            code("code", title: "Подтвердите почту", d, desk: { close(); Nav.shared.open(path: "/messages/support") }, resend: { wait(try await API.shared.post("/api/me/verify"), 60) }, submit: { c in
                let _: JSONValue = try await API.shared.post("/api/auth/code", ["email": email, "code": c])
                return .done(FigDone(title: "Почта подтверждена", sub: "Важные письма придут на неё.", pill: "Код принят", safe: "Аккаунт защищён", then: {
                    await AppState.shared.refreshMe()
                    close()
                    return nil
                }))
            })
        }
    }
}
