import SwiftUI

// Карточка входа с фигурой (26.12, по видео владельца и макету «Торгана: вид в приложении»; на сайте — authcard.js).
// Здесь — шаги и ход событий: проверка, «верно», «неверно», успех. Вид — FigureCard.swift, поле — FigureField.swift.

/// Строка под полем.
enum FigNote: Equatable {
    case none, rules, resend
    case text(String)
    case link(String, String)         // текст и ссылка за ним
    case error(String, String?)       // ошибка и ссылка
    case safe(String)                 // щиток и текст
}

/// Шаг карточки: что на экране и что делать по кнопке.
struct FigStep {
    enum Kind { case text, email, password, code }
    let id: String
    let fig: Fig
    let kind: Kind
    var title: String
    var sub: String
    var change = false                // под заголовком — почта и «Изменить» (к шагу prev)
    var label = ""
    var content: UITextContentType?
    var access = ""                   // имя поля для проверок
    var user = ""                     // почта рядом с паролем — для «Связки ключей»
    var note = FigNote.none
    var link: (@MainActor () -> Void)?
    var cta: String
    var busy = "Минутку…"
    var dots = (0, 0)
    var prev: String?
    var seg: Int?                     // 0 — «Вход», 1 — «Регистрация»
    var low: CGFloat = 0              // сдвиг кнопки: строки под полем нет — кнопка ближе
    var consent = false
    var help = false                  // «Проверьте «Спам»» и «Написать в поддержку» (GuestDesk.swift)
    var who = ""                      // имя — для чата с поддержкой
    var desk: (@MainActor () -> Void)?   // вошедшему — его обычный чат с поддержкой
    var shut = false                  // замок открыт и защёлкнется при успехе
    var instant = false               // без запроса к серверу
    var initial = ""
    var fill = false                  // подставить initial и при ходе вперёд
    var side: (@MainActor (String) -> Void)?   // «Связка ключей» на шаге почты отдаёт и пароль — запоминаем для следующего шага
    let valid: @MainActor (String) -> Bool
    var resend: (@MainActor () async throws -> Date)?
    let submit: @MainActor (String) async throws -> FigOutcome
    var until = Date.distantPast      // когда можно отправить код ещё раз
}

struct FigDone {
    let title: String
    let sub: String
    let pill: String
    let safe: String
    /// Открыть дальше; текст — если не вышло (кнопка «Попробовать ещё раз»).
    let then: @MainActor () async -> String?
}

enum FigOutcome {
    case step(String, mid: String = "Готово")   // следующий шаг; mid — что получилось («Код отправлен»), с галочкой на фигуре
    case done(FigDone)
}

/// «Не подошло»: поле очищается. Прочие ошибки (нет связи) показываем, введённое остаётся.
struct FigRefusal: Error {
    let title: String
    let sub: String
    let note: String
    var link: String?
    static func code(_ e: Error) -> Error {
        guard let e = e as? APIError, e.status == 400 else { return e }
        return FigRefusal(title: "Неверный код", sub: "Проверьте цифры и попробуйте ещё раз.", note: e.message.contains("Неверный") ? "Код не подошёл" : e.message)
    }
}

enum FigRules {
    static let all: [(String, @Sendable (String) -> Bool)] = [
        ("8 символов", { $0.count >= 8 }),
        ("Заглавная", { $0.contains { $0.isUppercase } }),
        ("Цифра", { $0.contains { $0.isNumber } })]
    static func strong(_ p: String) -> Bool { all.allSatisfy { $0.1(p) } }
    static func looksLikeMail(_ s: String) -> Bool {
        s.trimmingCharacters(in: .whitespaces).firstMatch(of: #/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/#) != nil
    }
}

@MainActor
final class FigureModel: ObservableObject {
    enum Phase { case idle, busy, ok, bad }

    let make: @MainActor (String) -> FigStep
    let first: String
    @Published private(set) var step: FigStep
    @Published private(set) var turn = 0            // номер показа шага: у каждого своё поле
    @Published private(set) var dir: CGFloat = 1
    @Published var value = ""
    @Published private(set) var title: String
    @Published private(set) var sub: String
    @Published private(set) var change: Bool
    @Published private(set) var note: FigNote
    @Published private(set) var phase = Phase.idle  // цвет кнопки и поля
    @Published private(set) var narrow = false      // кнопка сжата в круг
    @Published private(set) var tint = FigTint.blue
    @Published private(set) var glyph = true
    @Published private(set) var open: Bool
    @Published private(set) var check: CGFloat = 0
    @Published private(set) var cross: CGFloat = 0
    @Published private(set) var mark = false
    @Published private(set) var signed = false      // дуга в кнопке замкнулась — галочка
    @Published private(set) var wave = false        // зелёный пробежал по полю
    @Published private(set) var red = false
    @Published private(set) var busy = false
    @Published private(set) var over = false        // успех: поля и кнопки больше нет
    @Published private(set) var gather = false      // поле или клетки собираются к середине
    @Published private(set) var pill = false
    @Published private(set) var stuck = false       // вошли, но дальше не открылось
    @Published private(set) var haloOk = 0.0
    @Published private(set) var haloNo = 0.0
    @Published private(set) var burstAt: Date?
    // Каждый +1 — одно движение.
    @Published private(set) var shake: CGFloat = 0
    @Published private(set) var wobble: CGFloat = 0
    @Published private(set) var bump: CGFloat = 0
    @Published private(set) var cheer: CGFloat = 0
    @Published private(set) var sheen: CGFloat = 0
    @Published private(set) var hop: CGFloat = 0
    @Published private(set) var ripple = 0
    @Published private(set) var nudge: CGFloat = 0
    @Published var agreed: Set<FigureAgree.Item> = []       // какие согласия отмечены
    @Published var focused = false
    @Published private(set) var until = Date.distantPast
    @Published private(set) var fails = 0
    private(set) var ended: FigDone?
    private var failed = false                      // показана ошибка: начали вводить заново — возвращаем обычные слова

    init(start: String, make: @escaping @MainActor (String) -> FigStep) {
        let s = make(start)
        self.make = make
        first = start
        step = s
        title = s.title
        sub = s.sub
        change = s.change
        note = s.note
        open = s.shut
        value = s.initial
        until = s.until
    }

    var ready: Bool { step.valid(value) && (!step.consent || allAgreed) }
    var allAgreed: Bool { agreed.count == FigureAgree.Item.allCases.count }
    private var calm: Bool { UIAccessibility.isReduceMotionEnabled }
    private func pause(_ ms: Double) async { try? await Task.sleep(for: .milliseconds(calm ? min(ms, 60) : ms)) }
    /// Круг загрузки виден хотя бы столько: кнопка успевает сжаться. Ответ пришёл позже — не ждём ни мгновения.
    private static let morph = 640.0
    static let soft = Animation.spring(response: 0.62, dampingFraction: 1)
    static let pop = Animation.spring(response: 0.5, dampingFraction: 0.6)

    /// Назад, к прошлому шагу; false — это первый шаг.
    func back() -> Bool {
        guard !busy, !over, let p = step.prev else { return false }
        Task { await go(p, -1) }
        return true
    }

    func pick(_ id: String) {
        guard !busy, !over, id != step.id else { return }
        Haptic.select()
        Task { await go(id, id == first ? -1 : 1) }
    }

    /// Ошибку прочитали и вводят заново — заголовок и подсказка снова обычные.
    func typed() {
        guard failed, !busy, !value.isEmpty else { return }
        failed = false
        withAnimation(Self.soft) { title = step.title; sub = step.sub; change = step.change; note = step.note }
    }

    func say(_ n: FigNote) { withAnimation(Self.soft) { note = n } }

    func resend() async {
        guard !busy, let r = step.resend else { return }
        do { until = try await r(); say(.resend) } catch { say(.error(error.userMessage("Не получилось отправить код"), nil)) }
    }

    // MARK: - Ход

    private func go(_ id: String, _ d: CGFloat) async {
        busy = true
        failed = false
        let s = make(id), same = s.fig == step.fig
        dir = d
        bump += 1
        sheen += 1
        withAnimation(Self.soft) {
            step = s
            turn += 1
            value = d < 0 || s.fill || s.kind == .password ? s.initial : ""
            title = s.title; sub = s.sub; change = s.change; note = s.note
            until = s.until
            phase = .idle; narrow = false; signed = false; wave = false; red = false; tint = .blue; mark = false
        }
        withAnimation(Self.pop.delay(same ? 0.08 : 0)) { glyph = true; open = s.shut }
        await pause(240)
        check = 0; cross = 0
        busy = false
    }

    func advance() async {
        guard !busy, !over, step.valid(value) else { return }
        if step.consent && !allAgreed { nudge += 1; Haptic.warning(); return }
        busy = true
        failed = false
        if step.instant {
            if case .step(let id, _)? = try? await step.submit(value) { await go(id, 1) } else { busy = false }
            return
        }
        let v = value
        withAnimation(Self.soft) { phase = .busy; narrow = true; title = step.title; sub = step.sub; change = step.change; note = .text(step.busy) }
        bump += 1
        sheen += 1
        let from = Date()
        do {
            let r = try await step.submit(v)
            await pause(max(0, Self.morph - Date().timeIntervalSince(from) * 1000))
            switch r {
            case .done(let f): await success(f)
            case .step(let id, let mid): await pass(id, mid)
            }
        } catch {
            await pause(max(0, Self.morph - Date().timeIntervalSince(from) * 1000))
            await fail(error)
        }
    }

    /// Верно: зелёный пробегает по полю, кнопка зеленеет, замок защёлкивается или открывается.
    private func green() {
        withAnimation(.easeInOut(duration: 0.3)) { phase = .ok }
        withAnimation(.timingCurve(0.4, 0.1, 0.3, 1, duration: 0.48)) { wave = true }
        hop += 1
        signed = true
        if step.fig == .lock { withAnimation(Self.pop) { open = !step.shut } }
    }

    private func tick() async {
        withAnimation(.easeInOut(duration: 0.24)) { tint = .green; glyph = false }
        await pause(330)
        Haptic.success()
        check = 0; cross = 0; mark = true
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.23)) { check = 1 }
        await pause(330)
    }

    /// Следующий шаг — только после полной анимации: поле зеленеет, фигура получает галочку, внизу — что получилось.
    private func pass(_ id: String, _ mid: String) async {
        green()
        say(.safe(mid))
        await pause(470)
        await tick()
        bump += 1
        await pause(720)
        await go(id, 1)
    }

    private func success(_ f: FigDone) async {
        green()
        say(.none)
        await pause(470)
        await tick()
        cheer += 1
        withAnimation(Self.soft) { title = f.title; sub = f.sub; change = false }
        await pause(170)
        withAnimation(.easeOut(duration: 0.28)) { haloOk = 1 }
        if !calm { burstAt = .now }
        await pause(400)
        withAnimation(.easeOut(duration: 1.3)) { haloOk = 0.22 }
        await pause(300)
        ended = f
        focused = false
        withAnimation(.spring(response: 0.7, dampingFraction: 1)) { over = true }
        await pause(90)
        withAnimation(.timingCurve(0.5, 0, 0.6, 1, duration: 0.4)) { gather = true }
        await pause(320)
        withAnimation(Self.soft) { pill = true; note = .safe(f.safe) }
        await pause(1500)     // дать прочитать и доиграть вспышке
        await finish()
    }

    /// Открыть Торгану (или закрыть карточку); не вышло — кнопка «Попробовать ещё раз».
    func finish() async {
        guard let f = ended else { return }
        withAnimation(Self.soft) { stuck = false }
        if let problem = await f.then() { withAnimation(Self.soft) { stuck = true; note = .error(problem, "Ещё раз") } }
    }

    private func fail(_ e: Error) async {
        let r = e as? FigRefusal
        Haptic.error()
        shake += 1
        wobble += 1
        ripple += 1
        mark = false; check = 0; cross = 0
        withAnimation(.easeInOut(duration: 0.2)) { phase = .bad; tint = .red; red = true; glyph = false }
        withAnimation(.easeOut(duration: 0.24)) { haloNo = 1 }
        withAnimation(Self.soft) { title = r?.title ?? "Не получилось"; sub = r?.sub ?? e.userMessage("Нет связи с Торганой — попробуйте ещё раз"); change = false; note = .none }
        await pause(140)
        mark = true
        withAnimation(.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.27)) { cross = 1 }
        await pause(300)
        withAnimation(.easeIn(duration: 0.7)) { haloNo = 0 }
        say(r.map { .error($0.note, $0.link) } ?? step.note)
        await pause(1000)
        if r != nil || step.kind == .code { withAnimation(.easeIn(duration: 0.2)) { value = "" } }
        await pause(430)
        withAnimation(.easeInOut(duration: 0.24)) { red = false; tint = .blue; mark = false }
        withAnimation(Self.pop) { glyph = true }
        bump += 1
        if r != nil { withAnimation(Self.soft) { sub = step.sub; change = step.change } }
        await pause(140)
        withAnimation(Self.soft) { phase = .idle; narrow = false }
        fails += 1
        failed = true
        busy = false
    }
}
