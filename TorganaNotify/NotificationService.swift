import UserNotifications
import Intents

/// Уведомления «вариант Б» (холст 16.12): фото объявления справа, в сообщениях — аватар собеседника вместо значка приложения.
/// Сервер кладёт в push полный адрес фото (`image`) и собеседника (`sender`: id, name, avatar) и ставит mutable-content.
/// Здесь — только скачать картинки (не дольше ~8 секунд) и отдать системе; не получилось — уведомление приходит как есть.
final class NotificationService: UNNotificationServiceExtension, @unchecked Sendable {
    private var handler: ((UNNotificationContent) -> Void)?
    private var best: UNMutableNotificationContent?

    override func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        handler = contentHandler
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { contentHandler(request.content); return }
        best = request.content.mutableCopy() as? UNMutableNotificationContent   // если время выйдет — отдать как есть
        let info = request.content.userInfo
        let image = (info["image"] as? String).flatMap(URL.init(string:))
        let sender = info["sender"] as? [String: Any]
        let name = sender?["name"] as? String ?? ""
        let personId = sender?["id"] as? String ?? name
        let avatar = (sender?["avatar"] as? String).flatMap(URL.init(string:))
        let box = Box(content)
        Task {
            let content = box.content
            async let photo = Self.download(image)
            async let face = Self.download(avatar)
            let (p, f) = await (photo, face)
            if let p, let a = Self.attachment(p) { content.attachments = [a] }
            let result: UNNotificationContent = name.isEmpty ? content : (Self.message(content, from: name, id: personId, face: f?.data) ?? content)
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
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("TorganaApp (iOS; notification)", forHTTPHeaderField: "User-Agent")
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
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
