import SwiftUI
import PhotosUI

/// Переписка и сервер: опрос раз в 2,5 секунды, отправка текста и вложений (одна загрузка за раз, с отменой),
/// правка своего сообщения, торг, блокировка. Экран (ChatView) только показывает это состояние и передаёт действия.
@MainActor
final class ChatModel: ObservableObject {
    let kind: ChatView.Kind
    @Published private(set) var data: ChatData?
    @Published private(set) var messages: [Message] = []
    /// Свои сообщения, которые ещё летят или не отправились, — в ленте сразу, в конце (как в Telegram).
    @Published private(set) var outbox: [Message] = [] {
        didSet { if outbox != oldValue { ChatDrafts.update(kind) { $0.outbox = outbox } } }
    }
    @Published private(set) var offers: [Offer] = []
    @Published private(set) var deal: DealState?
    @Published private(set) var safety: ChatSafety?   // 1.75.0: поддержка в чате, закрыт ли чат
    @Published private(set) var readUpTo = 0
    @Published private(set) var typing = false
    @Published private(set) var error: String?
    @Published private(set) var sending = false
    @Published var replyTo: Message?
    @Published var editing: Message?                  // правка своего сообщения
    @Published private(set) var pending: PendingUpload? // вложение, которое сейчас загружается (в ленте)
    /// Поддержка: вопрос, чей это чат. nil — чистый лист: номер появится с первым сообщением.
    @Published private(set) var question: SupportQuestion?
    /// К чему приложат новый вопрос (карточка над полем, можно убрать).
    @Published var about: SupportAbout?
    private(set) var askID: Int?
    private var asking = false

    private var uploadTask: Task<Void, Never>?
    private var uploadID = UUID()
    private var editsSince: Double = 0                 // время сервера прошлого опроса — правки после него
    private var lastTypingPing = Date.distantPast
    private var localID = 0
    private var seenReported = false                   // счётчики непрочитанного обновлены после открытия
    /// Чья это переписка: после переключения аккаунта ничего не отправлять и не запрашивать от имени другого.
    private let owner = AppState.shared.session
    /// Текст, набранный в прошлый раз (приложение выгружалось), — полю ввода один раз.
    private var restoredText: String?

    init(kind: ChatView.Kind) {
        self.kind = kind
        if case .ask(let id, _) = kind { askID = id }
        // Неотправленное в прошлый раз — снова в очередь: уйдёт после первого опроса (если сервер его уже принял — опрос это покажет).
        let draft = ChatDrafts.load(kind)
        restoredText = draft.text.isEmpty ? nil : draft.text
        localID = draft.outbox.map(\.id).min().map { min($0, 0) } ?? 0
        outbox = draft.outbox.map { var m = $0; if m.sendState != .failed { m.sendState = .waiting }; return m }
    }

    /// Набранный в прошлый раз текст — один раз, при открытии.
    func takeDraft() -> String? { defer { restoredText = nil }; return restoredText }

    /// Поле ввода изменилось — запомнить (правка своего сообщения — не черновик).
    func saveDraft(_ text: String) {
        guard editing == nil else { return }
        ChatDrafts.update(kind) { $0.text = text }
    }

    private var mine: Bool { AppState.shared.session == owner }

    var convId: Int? { if case .conv(let id) = kind { return id } else { return nil } }

    // MARK: опрос

    func poll() async {
        guard mine else { return }
        let after = messages.last?.id ?? 0
        do {
            switch kind {
            case .conv(let id):
                let r: ChatData = try await API.shared.get("/api/conversations/\(id)", query: ["after": String(after), "seen": "1", "edits": String(Int(editsSince))])
                // Опрос раз в 2,5 с: менять только то, что изменилось, — иначе экран перерисовывался бы целиком каждый раз.
                if data == nil || r.listing != data?.listing || r.other != data?.other || r.block != data?.block
                    || r.conversation?.role != data?.conversation?.role { data = r }
                merge(r.messages)
                for e in r.edited ?? [] { apply(e.id, body: e.body, editedAt: e.editedAt) }
                if let n = r.now { editsSince = n }
                if let o = r.offers, o != offers { offers = o }
                if let d = r.deal, d != deal { deal = d }
                if r.safety != safety { safety = r.safety }
                if let u = r.readUpTo, u != readUpTo { readUpTo = u }
                if (r.typing ?? false) != typing { typing = r.typing ?? false }
            case .support:
                let r: SupportData = try await API.shared.get("/api/support", query: ["after": String(after)])
                merge(r.messages); drop(r.gone)
            case .ask:
                guard let askID else { break }   // чистый лист — спрашивать нечего
                let r: SupportData = try await API.shared.get("/api/support", query: ["t": String(askID), "after": String(after)])
                if let q = r.question, q != question { question = q }
                merge(r.messages); drop(r.gone)
            case .guest:
                let r: SupportData = try await API.shared.get("/api/guest/support", query: ["after": String(after)])
                merge(r.messages); drop(r.gone)
                GuestDesk.shared.seen(any: !messages.isEmpty)
            }
            error = nil
            // Прочитали — число на вкладке «Сообщения» и на значке приложения сразу, а не через полминуты.
            if !seenReported, convId != nil || askID != nil { seenReported = true; Task { await AppState.shared.refreshMe() } }
            // Опрос прошёл — связь есть: ждавшее сети уходит (уже принятое сервером опрос убрал из очереди выше).
            flushWaiting()
        } catch {
            if messages.isEmpty { self.error = error.userMessage() }
        }
    }

    /// Сделка: deal (да/нет), issue (жалоба модератору); отзыв — ReviewFormSheet. Ответ — новое состояние сделки.
    func dealAction(_ what: String, _ body: [String: JSONValue]) async -> Bool {
        guard let id = convId else { return false }
        do {
            let r: DealResult = try await API.shared.post("/api/conversations/\(id)/\(what)", body)
            if let d = r.deal {
                if what == "deal", d.confirmed == true, deal?.confirmed != true { RateAsk.dealDone() }
                if what == "issue" { RateAsk.bad() }
                deal = d
            }
            return true
        } catch {
            AppState.shared.show(error.userMessage(), bad: true)
            return false
        }
    }

    /// 21.12: после отзыва — свежее состояние сделки (отзыв на проверке, опубликован).
    func reloadDeal() async {
        guard let id = convId else { return }
        if let r: ChatData = try? await API.shared.get("/api/conversations/\(id)", query: ["after": "999999999"]), let d = r.deal { deal = d }
    }

    private func apply(_ id: Int, body: String, editedAt: Double?) {
        guard let i = messages.firstIndex(where: { $0.id == id }), messages[i].body != body || messages[i].editedAt == nil else { return }
        messages[i].body = body
        messages[i].editedAt = editedAt ?? Date().timeIntervalSince1970 * 1000
    }

    /// Поддержка удалила сообщение — оно пропадает и из открытого чата.
    private func drop(_ gone: [Int]?) {
        guard let gone, messages.contains(where: { gone.contains($0.id) }) else { return }
        messages.removeAll { gone.contains($0.id) }
    }

    private func merge(_ new: [Message]) {
        let known = Set(messages.map(\.id))
        let fresh = new.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return }
        messages = (messages + fresh).sorted { $0.id < $1.id }
        let left = Self.settle(outbox, arrived: fresh)
        if left.count != outbox.count { outbox = left }
    }

    /// Своё сообщение уже на сервере (ответ на отправку потерялся при обрыве связи или опрос пришёл раньше ответа) —
    /// его копия из очереди убирается: ни дубля в ленте, ни повторной отправки. Пара — тот же текст, тот же ответ на,
    /// время в пределах 15 минут; каждое пришедшее закрывает одну, самую раннюю копию.
    nonisolated static func settle(_ outbox: [Message], arrived: [Message]) -> [Message] {
        var left = outbox
        for m in arrived where m.mine {
            if let i = left.firstIndex(where: { $0.body == m.body && $0.reply?.id == m.reply?.id
                && abs(($0.createdAt ?? 0) - (m.createdAt ?? 0)) < 15 * 60_000 }) {
                left.remove(at: i)
            }
        }
        return left
    }

    // MARK: текст

    /// Отправить текст сразу (как в Telegram): пузырь появляется мгновенно с часиками, поле очищается, ответ сервера
    /// заменяет его настоящим сообщением. Не ушло — пузырь «Не отправлено», нажатие — повторить.
    /// sticker — стикер: текст — его подпись (её увидят сайт и старые версии).
    @discardableResult
    func enqueue(_ text: String, sticker: String? = nil) -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }
        localID -= 1
        let reply = replyTo.map { Quote(id: $0.id, mine: $0.mine, body: $0.body, photo: $0.photo.map(JSONValue.string), video: $0.video != nil, file: $0.file != nil, kind: $0.kind) }
        let m = Message(id: localID, mine: true, body: body, photo: nil, video: nil, file: nil, kind: nil, offerId: nil, reply: reply,
                        createdAt: Date().timeIntervalSince1970 * 1000, read: false, editedAt: nil, sendState: .sending, sticker: sticker)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { outbox.append(m) }
        Haptic.tap()
        let replyID = replyTo?.id
        replyTo = nil
        if sticker == nil { ChatDrafts.update(kind) { $0.text = "" } }
        Task { await deliver(m, replyID: replyID) }
        return true
    }

    /// Повторить неотправленное.
    func retry(_ m: Message) {
        guard let i = outbox.firstIndex(where: { $0.id == m.id }) else { return }
        outbox[i].sendState = .sending
        Haptic.tap()
        Task { await deliver(outbox[i], replyID: m.reply?.id) }
    }

    /// Связь есть — отправить всё, что ждало сети, по порядку.
    func flushWaiting() {
        let ready = outbox.filter { $0.sendState == .waiting }
        guard !ready.isEmpty, Connectivity.isOnline else { return }
        for m in ready {
            if let i = outbox.firstIndex(where: { $0.id == m.id }) { outbox[i].sendState = .sending }
        }
        Task { for m in ready { await deliver(m, replyID: m.reply?.id) } }
    }

    /// Убрать неотправленное.
    func discard(_ m: Message) {
        withAnimation(.easeOut(duration: 0.2)) { outbox.removeAll { $0.id == m.id } }
    }

    private func deliver(_ m: Message, replyID: Int?) async {
        // Убрали из очереди, пока ждало, или опрос показал, что сервер его уже принял, — не отправлять.
        guard mine, outbox.contains(where: { $0.id == m.id }) else { return }
        var payload: [String: JSONValue] = ["body": .string(m.body ?? "")]
        if let s = m.sticker { payload["sticker"] = .string(s) }
        if let replyID { payload["replyTo"] = .number(Double(replyID)) }
        if case .guest(let email, let name) = kind { payload["email"] = .string(email); payload["name"] = .string(name) }
        do {
            let sent = try await post(payload)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                outbox.removeAll { $0.id == m.id }
                merge([sent])
            }
        } catch {
            guard let i = outbox.firstIndex(where: { $0.id == m.id }) else { return }
            // Нет сети или оборвалось — часики остаются, уйдёт само (flushWaiting после первого удачного опроса).
            // Сервер отказал (заблокирован, слишком длинно) — «Не отправлено» с причиной по нажатию.
            if error.isOffline { outbox[i].sendState = .waiting } else { outbox[i].sendState = .failed; Haptic.error() }
        }
    }

    /// Сохранить правку своего сообщения. true — получилось, поле ввода можно очистить.
    func saveEdit(_ text: String) async -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, let e = editing, let id = convId else { return false }
        sending = true
        defer { sending = false }
        do {
            let r: SentMessage = try await API.shared.send("PATCH", "/api/conversations/\(id)/messages/\(e.id)", body: ["body": body])
            apply(e.id, body: r.message.body ?? body, editedAt: r.message.editedAt)
            editing = nil
            Haptic.tap()
            return true
        } catch {
            AppState.shared.fail(error, "Не сохранилось")
            return false
        }
    }

    /// Своё сообщение с текстом, не предложение цены, не старше 48 часов (как на сервере).
    func canEdit(_ m: Message) -> Bool {
        guard m.mine, m.sticker == nil, convId != nil, (m.kind ?? "").isEmpty, let b = m.body, !b.isEmpty, let t = m.createdAt else { return false }
        return Date().timeIntervalSince1970 * 1000 - t < 48 * 3600 * 1000
    }

    /// Куда отправлять: переписка или поддержка.
    private var path: String {
        switch kind {
        case .conv(let id): return "/api/conversations/\(id)/messages"
        case .support, .ask: return "/api/support/messages"
        case .guest: return "/api/guest/support"
        }
    }

    /// Отправка вложения (photo, video, file — имя загруженного файла).
    private func send(_ fields: [String: JSONValue]) async throws {
        var payload = fields
        if let r = replyTo { payload["replyTo"] = .number(Double(r.id)) }
        let sent = try await post(payload)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { merge([sent]) }
    }

    /// Запрос на отправку. На чистом листе поддержки первое сообщение заводит вопрос, остальные ждут его номера —
    /// иначе два быстрых сообщения завели бы два вопроса.
    private func post(_ fields: [String: JSONValue]) async throws -> Message {
        var payload = fields
        if case .ask = kind {
            while askID == nil, asking { try await Task.sleep(nanoseconds: 60_000_000) }
            if let askID { payload["t"] = .number(Double(askID)) } else {
                asking = true
                payload["new"] = .bool(true)
                if let about { payload["about"] = .string(about.ref) }
            }
        }
        defer { asking = false }
        let r: SentMessage = try await API.shared.post(path, payload)
        if let q = r.question, case .ask = kind { askID = q.id; about = nil; withAnimation(.easeOut(duration: 0.2)) { question = q } }
        return r.message
    }

    /// «Помогло?»: «Да» закрывает вопрос, «Нет» возвращает его модератору.
    func rate(_ yes: Bool) async {
        guard let askID else { return }
        do {
            let r: SupportRated = try await API.shared.post("/api/support/\(askID)/helped", ["yes": yes])
            withAnimation(.spring(response: 0.35, dampingFraction: 0.9)) { question = r.question }
            if yes { Haptic.success() } else { Haptic.tap() }
            await poll()
        } catch { AppState.shared.fail(error) }
    }

    func pingTyping(_ t: String) {
        guard let id = convId, !t.isEmpty, Date().timeIntervalSince(lastTypingPing) > 3 else { return }
        lastTypingPing = Date()
        Task { _ = try? await API.shared.post("/api/conversations/\(id)/typing") }
    }

    // MARK: вложения

    /// Одна загрузка за раз; крестик на превью в ленте отменяет её (Task.cancel → запрос прерывается).
    private func startUpload(_ op: @escaping () async -> Void) {
        uploadTask?.cancel()
        let id = UUID()
        uploadID = id
        uploadTask = Task { await op(); if uploadID == id { pending = nil; uploadTask = nil } }
    }

    func cancelUpload() {
        uploadTask?.cancel()
        pending = nil
    }

    func upload(photos items: [PhotosPickerItem]) {
        startUpload { [self] in await Uploader.send(photos: items, pending: { pending = $0 }, deliver: deliver) }
    }

    func upload(file url: URL) {
        startUpload { [self] in await Uploader.send(file: url, pending: { pending = $0 }, deliver: deliver) }
    }

    /// Вложение уходит своим сообщением, без набранного текста; ответ на сообщение — вместе с ним.
    private func deliver(_ body: [String: JSONValue]) async throws {
        try await send(body.merging(["body": .string("")]) { a, _ in a })
        replyTo = nil
    }

    func upload(video item: PhotosPickerItem) {
        startUpload { [self] in
            pending = PendingUpload(kind: .video, note: "Готовим видео…")
            guard let movie = try? await item.loadTransferable(type: Movie.self) else {
                if !Task.isCancelled { AppState.shared.show("Не удалось открыть видео", bad: true) }
                return
            }
            defer { try? FileManager.default.removeItem(at: movie.url) }
            let poster = await VideoFrame.poster(movie.url)
            pending = PendingUpload(kind: .video, preview: poster, progress: 0, note: "Загружается · 0%")
            do {
                let file = try await Uploader.video(movie.url) { p in
                    Task { @MainActor in
                        guard self.pending?.kind == .video else { return }
                        self.pending?.progress = p
                        self.pending?.note = "Загружается · \(Int(p * 100))%"
                    }
                }
                try Task.checkCancellation()
                pending?.note = "Отправляем…"
                try await send(["body": .string(""), "video": .string(file)])
                replyTo = nil
                Haptic.tap()
            } catch {
                AppState.shared.fail(error, "Видео не отправилось")
            }
        }
    }

    // MARK: торг и блокировка

    var canOffer: Bool {
        data?.conversation?.role == "buyer" && data?.listing?.status == "active" && (data?.listing?.bargain ?? true) && data?.listing?.price != nil
    }

    func makeOffer(_ price: Int) async -> String? {
        guard let id = convId else { return nil }
        do {
            let r: OfferResult = try await API.shared.post("/api/conversations/\(id)/offer", ["price": price])
            offers = r.offers ?? offers
            await poll()
            Haptic.success()
            return nil
        } catch { return error.userMessage() }
    }

    @discardableResult
    func act(_ o: Offer, _ action: String, price: Int? = nil) async -> String? {
        do {
            let body: [String: Int] = price.map { ["price": $0] } ?? [:]
            let r: OfferResult = try await API.shared.post("/api/offers/\(o.id)/\(action)", body)
            offers = r.offers ?? offers
            await poll()
            if action == "accept" { Haptic.success() } else { Haptic.tap() }
            return nil
        } catch {
            let msg = error.userMessage()
            AppState.shared.show(msg, bad: true)
            return msg
        }
    }

    // MARK: защита переписки (1.75.0)

    /// Последнее сообщение собеседника с предупреждением — под ним кнопка «Позвать поддержку».
    var lastRiskId: Int? { messages.last { $0.risk != nil }?.id }

    /// Позвать поддержку в чат. true — позвали.
    func callHelp() async -> Bool {
        guard let id = convId else { return false }
        do {
            _ = try await API.shared.post("/api/conversations/\(id)/help")
            await poll()
            Haptic.success()
            AppState.shared.show("Поддержка позвана — скоро подключится к чату")
            return true
        } catch { AppState.shared.fail(error); return false }
    }

    func toggleBlock() async {
        guard let o = data?.other else { return }
        do {
            if data?.block == "me" {
                _ = try await API.shared.send("DELETE", "/api/blocks/\(o.id)", body: Optional<[String: String]>.none) as JSONValue
                AppState.shared.show("Разблокирован")
            } else {
                _ = try await API.shared.post("/api/blocks", ["userId": o.id], as: JSONValue.self)
                AppState.shared.show("Заблокирован — больше не сможет вам писать")
            }
            await poll()
        } catch { AppState.shared.fail(error) }
    }
}
