import Foundation

/// Черновик переписки на этом iPhone: набранный текст и неотправленные сообщения. Переживает выгрузку приложения
/// (как в Telegram: закрыли, открыли — текст в поле, сообщения с часиками ушли, как только появилась сеть).
/// Свой у каждого аккаунта и каждой переписки; пустой — удаляется.
struct ChatDraft: Codable, Equatable {
    var text = ""
    var outbox: [Message] = []
    var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && outbox.isEmpty }
}

@MainActor
enum ChatDrafts {
    private static func key(_ kind: ChatView.Kind) -> String? {
        guard let uid = AppState.shared.session else { return nil }
        switch kind {
        case .conv(let id): return "chat.draft.\(uid).\(id)"
        case .support: return "chat.draft.\(uid).support"
        case .ask(let id, _): return id.map { "chat.draft.\(uid).ask.\($0)" }   // чистый лист — всегда с начала
        case .guest: return nil
        }
    }

    /// Начало нового вопроса в поддержку: ставит экран, откуда пришли («Нет доступа к этой почте»), чат забирает один раз.
    static var opening: String?

    static func load(_ kind: ChatView.Kind) -> ChatDraft {
        guard let key = key(kind), let data = UserDefaults.standard.data(forKey: key),
              let d = try? JSONDecoder().decode(ChatDraft.self, from: data) else { return ChatDraft() }
        return d
    }

    static func update(_ kind: ChatView.Kind, _ change: (inout ChatDraft) -> Void) {
        guard let key = key(kind) else { return }
        var d = load(kind)
        let was = d
        change(&d)
        guard d != was else { return }
        if d.isEmpty { UserDefaults.standard.removeObject(forKey: key) }
        else if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// Вышли из аккаунта сами — его черновики (переписки и объявления) с этого iPhone стереть.
    static func forget(user uid: Int) {
        let d = UserDefaults.standard
        for k in d.dictionaryRepresentation().keys where k.hasPrefix("chat.draft.\(uid).") || k == "editor.draft.\(uid)" {
            d.removeObject(forKey: k)
        }
    }

    /// Черновик есть — для строки в списке переписок («Черновик: …»).
    static func text(conv id: Int) -> String? {
        let t = load(.conv(id)).text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}
