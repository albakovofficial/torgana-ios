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
    @Published private(set) var outbox: [Message] = []
    @Published private(set) var offers: [Offer] = []
    @Published private(set) var deal: DealState?
    @Published private(set) var readUpTo = 0
    @Published private(set) var typing = false
    @Published private(set) var error: String?
    @Published private(set) var sending = false
    @Published var replyTo: Message?
    @Published var editing: Message?                  // правка своего сообщения
    @Published private(set) var pending: PendingUpload? // вложение, которое сейчас загружается (в ленте)

    private var uploadTask: Task<Void, Never>?
    private var uploadID = UUID()
    private var editsSince: Double = 0                 // время сервера прошлого опроса — правки после него
    private var lastTypingPing = Date.distantPast
    private var localID = 0

    init(kind: ChatView.Kind) { self.kind = kind }

    var convId: Int? { if case .conv(let id) = kind { return id } else { return nil } }

    // MARK: опрос

    func poll() async {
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
                if let u = r.readUpTo, u != readUpTo { readUpTo = u }
                if (r.typing ?? false) != typing { typing = r.typing ?? false }
            case .support:
                let r: SupportData = try await API.shared.get("/api/support", query: ["after": String(after)])
                merge(r.messages)
            }
            error = nil
        } catch {
            if messages.isEmpty { self.error = error.userMessage() }
        }
    }

    /// Сделка: deal (да/нет), praise (метки), issue (жалоба модератору). Ответ — новое состояние сделки.
    func dealAction(_ what: String, _ body: [String: JSONValue]) async -> Bool {
        guard let id = convId else { return false }
        do {
            let r: DealResult = try await API.shared.post("/api/conversations/\(id)/\(what)", body)
            if let d = r.deal { deal = d }
            return true
        } catch {
            AppState.shared.show(error.userMessage(), bad: true)
            return false
        }
    }

    private func apply(_ id: Int, body: String, editedAt: Double?) {
        guard let i = messages.firstIndex(where: { $0.id == id }), messages[i].body != body || messages[i].editedAt == nil else { return }
        messages[i].body = body
        messages[i].editedAt = editedAt ?? Date().timeIntervalSince1970 * 1000
    }

    private func merge(_ new: [Message]) {
        let known = Set(messages.map(\.id))
        let fresh = new.filter { !known.contains($0.id) }
        guard !fresh.isEmpty else { return }
        messages = (messages + fresh).sorted { $0.id < $1.id }
    }

    // MARK: текст

    /// Отправить текст сразу (как в Telegram): пузырь появляется мгновенно с часиками, поле очищается, ответ сервера
    /// заменяет его настоящим сообщением. Не ушло — пузырь «Не отправлено», нажатие — повторить.
    func enqueue(_ text: String) -> Bool {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }
        localID -= 1
        let reply = replyTo.map { Quote(id: $0.id, mine: $0.mine, body: $0.body, photo: $0.photo.map(JSONValue.string), video: $0.video != nil, file: $0.file != nil, kind: $0.kind) }
        let m = Message(id: localID, mine: true, body: body, photo: nil, video: nil, file: nil, kind: nil, offerId: nil, reply: reply,
                        createdAt: Date().timeIntervalSince1970 * 1000, read: false, editedAt: nil, sendState: .sending)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) { outbox.append(m) }
        Haptic.tap()
        let replyID = replyTo?.id
        replyTo = nil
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

    /// Убрать неотправленное.
    func discard(_ m: Message) {
        withAnimation(.easeOut(duration: 0.2)) { outbox.removeAll { $0.id == m.id } }
    }

    private func deliver(_ m: Message, replyID: Int?) async {
        var payload: [String: JSONValue] = ["body": .string(m.body ?? "")]
        if let replyID { payload["replyTo"] = .number(Double(replyID)) }
        do {
            let r: SentMessage = try await API.shared.post(path, payload)
            withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
                outbox.removeAll { $0.id == m.id }
                merge([r.message])
            }
        } catch {
            if let i = outbox.firstIndex(where: { $0.id == m.id }) { outbox[i].sendState = .failed }
            Haptic.error()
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
        guard m.mine, convId != nil, (m.kind ?? "").isEmpty, let b = m.body, !b.isEmpty, let t = m.createdAt else { return false }
        return Date().timeIntervalSince1970 * 1000 - t < 48 * 3600 * 1000
    }

    /// Куда отправлять: переписка или поддержка.
    private var path: String {
        switch kind {
        case .conv(let id): return "/api/conversations/\(id)/messages"
        case .support: return "/api/support/messages"
        }
    }

    /// Отправка вложения (photo, video, file — имя загруженного файла).
    private func send(_ fields: [String: JSONValue]) async throws {
        var payload = fields
        if let r = replyTo { payload["replyTo"] = .number(Double(r.id)) }
        let r: SentMessage = try await API.shared.post(path, payload)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) { merge([r.message]) }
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

    /// Фото — до 10 сразу, по очереди, в том порядке, в каком выбраны.
    func upload(photos items: [PhotosPickerItem]) {
        startUpload { [self] in
            for (i, item) in items.enumerated() {
                guard !Task.isCancelled else { return }
                guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { continue }
                pending = PendingUpload(kind: .photo, preview: img.resized(maxSide: 480), note: items.count > 1 ? "Фото \(i + 1) из \(items.count)" : "Загружается")
                do {
                    let file = try await Uploader.upload(img)
                    try Task.checkCancellation()
                    try await send(["body": .string(""), "photo": .string(file)])
                    replyTo = nil
                } catch {
                    AppState.shared.fail(error, "Фото не отправилось"); return
                }
            }
            Haptic.tap()
        }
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

    func upload(file url: URL) {
        startUpload { [self] in
            let scoped = url.startAccessingSecurityScopedResource()
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            if scoped { url.stopAccessingSecurityScopedResource() }
            pending = PendingUpload(kind: .file, name: url.lastPathComponent, size: size, note: "Загружается")
            do {
                let f = try await Uploader.file(url)
                try Task.checkCancellation()
                try await send(["body": .string(""), "file": .string(f.file)])
                replyTo = nil
                Haptic.tap()
            } catch {
                AppState.shared.fail(error, "Файл не отправился")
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
