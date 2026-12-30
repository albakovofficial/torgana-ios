import UserNotifications
import Intents

/// Уведомления «вариант Б» (холст 16.12): фото объявления справа, в сообщениях — аватар собеседника вместо значка Торганы.
/// В самом push — только общая фраза («Новое сообщение») и одноразовый адрес `full`: имя, текст и картинки сервер в Apple
/// не отправляет, их забираем здесь прямо у Торганы (сайт 1.154.0, `lib/push-body.js`) и показываем вместо фразы.
/// Не получилось за ~8 секунд — приходит общая фраза, нажатие всё равно открывает нужный экран.
final class NotificationService: UNNotificationServiceExtension, @unchecked Sendable {
    private var handler: ((UNNotificationContent) -> Void)?
    private var best: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        handler = contentHandler
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { contentHandler(request.content); return }
        best = request.content.mutableCopy() as? UNMutableNotificationContent   // если время выйдет — отдать как есть
        let link = (request.content.userInfo["full"] as? String).flatMap(Self.ours)
        let box = Box(content)
        Task {
            let content = box.content
            guard let link, let full = await Self.full(link) else { self.finish(content); return }
            if !full.title.isEmpty { content.title = full.title }
            content.body = full.body
            self.best = content.mutableCopy() as? UNMutableNotificationContent   // текст уже есть — картинки могут не успеть
            async let photo = Self.download(full.image.flatMap(URL.init(string:)))
            async let face = Self.download((full.sender?.avatar).flatMap(URL.init(string:)))
            let (p, f) = await (photo, face)
            if let p, let a = Self.attachment(p) { content.attachments = [a] }
            let who = full.sender
            let result: UNNotificationContent = who.map { Self.message(content, from: $0.name, id: $0.id, face: f?.data) ?? content } ?? content
            self.finish(result)
        }
    }

    override func serviceExtensionTimeWillExpire() {
        if let best { finish(best) }
    }

    private func finish(_ content: UNNotificationContent) {
        guard let h = handler else { return }
        handler = nil
        h(content)
    }

    /// Настоящее содержимое уведомления — ответ GET /api/push/body/<ключ>. Ключ одноразовый.
    private struct Full: Decodable, Sendable {
        struct Sender: Decodable, Sendable { let id: String; let name: String; let avatar: String? }
        let title: String
        let body: String
        let image: String?
        let sender: Sender?
    }
    /// Только адреса самой Торганы и только по HTTPS.
    private static func ours(_ link: String) -> URL? {
        guard let url = URL(string: link), url.scheme == "https", url.host() == "torgana.ru", url.path().hasPrefix("/api/push/body/") else { return nil }
        return url
    }
    private static func request(_ url: URL) -> URLRequest {
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("TorganaApp (iOS; notification)", forHTTPHeaderField: "User-Agent")
        return req
    }
    private static func full(_ url: URL) async -> Full? {
        guard let (data, resp) = try? await URLSession.shared.data(for: request(url)), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Full.self, from: data)
    }

    /// Сообщение от человека: система рисует его аватар (Communication Notifications, INSendMessageIntent).
    private static func message(_ content: UNMutableNotificationContent, from name: String, id: String, face: Data?) -> UNNotificationContent? {
        let person = INPerson(personHandle: INPersonHandle(value: id, type: .unknown), nameComponents: nil, displayName: name,
                              image: face.map { INImage(imageData: $0) }, contactIdentifier: nil, customIdentifier: id)
        let intent = INSendMessageIntent(recipients: nil, outgoingMessageType: .outgoingMessageText, content: content.body,
                                         speakableGroupName: nil, conversationIdentifier: content.threadIdentifier, serviceName: nil, sender: person, attachments: nil)
        if let face { intent.setImage(INImage(imageData: face), forParameterNamed: \.sender) }
        let interaction = INInteraction(intent: intent, response: nil)
        interaction.direction = .incoming
        interaction.donate(completion: nil)
        return try? content.updating(from: intent)
    }

    private struct File: Sendable { let url: URL; let data: Data }
    /// Содержимое уведомления переходит в задачу целиком и больше нигде не используется — передать его можно.
    private final class Box: @unchecked Sendable { let content: UNMutableNotificationContent; init(_ c: UNMutableNotificationContent) { content = c } }

    private static func download(_ url: URL?) async -> File? {
        guard let url else { return nil }
        guard let (data, resp) = try? await URLSession.shared.data(for: request(url)),
              (resp as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty, data.count < 8_000_000 else { return nil }
        let ext = url.pathExtension.isEmpty ? "jpg" : url.pathExtension.lowercased()
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
        guard (try? data.write(to: file)) != nil else { return nil }
        return File(url: file, data: data)
    }

    private static func attachment(_ f: File) -> UNNotificationAttachment? {
        try? UNNotificationAttachment(identifier: "photo", url: f.url, options: nil)
    }
}
