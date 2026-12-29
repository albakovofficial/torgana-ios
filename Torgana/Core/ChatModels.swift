import Foundation

// Ответы сервера для переписки: диалоги, сообщения, предложения цены, поддержка, загрузка вложений.

struct Person: Codable, Hashable {
    let id: Int
    let name: String
    let avatar: String?
    let rep: SellerFacts?
    /// Значки собеседника в переписке (печать у имени официального аккаунта и бренда).
    let badges: Badges?
    /// Что надето из коллекции: аватарка, рамка, обложка, имя (сайт 1.140.0).
    var style: PersonStyle? = nil
}

struct ConvItem: Codable, Identifiable, Hashable {
    let id: Int
    let listingId: Int?
    let title: String?
    let price: Int?
    let priceUnit: String?
    let status: String?
    let photo: String?
    let other: Person?
    let lastBody: String?
    let unread: Int?
    let updatedAt: Double?
    let role: String?
    let blocked: Bool?
    let lastMine: Int?
    /// 1.72.0: чат магазина, где я сотрудник.
    let shop: ShopRef?
}

/// Магазин, в чатах которого человек — сотрудник (1.72.0).
struct ShopRef: Codable, Hashable { let id: Int; let name: String }

/// Строка «Поддержка Торганы» в списке сообщений — как обычный чат: последнее сообщение, время, непрочитанные ответы.
/// lastMine, как в переписках: 0 — последнее от поддержки, 1 — моё отправлено, 2 — моё прочитано.
struct SupportSummary: Codable, Hashable {
    let lastBody: String?
    let updatedAt: Double?
    let lastMine: Int?
    let unread: Int?
    /// Открытый вопрос: waiting, work или answered (сайт с 1.152.0); нет открытого — nil.
    var state: String? = nil
}

/// support — nil, пока в поддержке нет ни одного сообщения (и на сервере до этой версии).
struct ConvList: Codable { let items: [ConvItem]; let support: SupportSummary? }

struct Quote: Codable, Hashable {
    let id: Int
    let mine: Bool?
    let body: String?
    let photo: JSONValue?
    let video: Bool?
    let file: Bool?
    let kind: String?
}

struct Offer: Codable, Hashable, Identifiable {
    let id: Int
    let price: Int
    let listingPrice: Int?
    let status: String          // pending, accepted, declined, withdrawn, countered
    let bySeller: Bool?
    let createdAt: Double?
}

struct Message: Codable, Identifiable, Hashable {
    let id: Int
    let mine: Bool
    var body: String?
    let photo: String?
    let video: String?          // 1.57.0: видео (адрес /uploads/…)
    let file: ChatFile?         // 1.57.0: документ
    let kind: String?
    let offerId: Int?
    let reply: Quote?
    let createdAt: Double?
    let read: Bool?
    var editedAt: Double?       // 1.57.0: изменено
    /// Только в приложении: своё сообщение ещё летит на сервер или не отправилось (сервер такого поля не шлёт).
    var sendState: SendState? = nil
    /// 1.72.0: кто из сотрудников ответил (видно только магазину) и автоответ магазина.
    var by: String? = nil
    var auto: Bool? = nil
    /// Стикер (сайт 1.140.0): имя рисунка; подпись — в body, её видят старые версии и сайт.
    var sticker: String? = nil
    /// 1.75.0: защита переписки (считает сервер, lib/safety.js сайта). risk — предупреждение под сообщением собеседника;
    /// links — ссылки в тексте (перед переходом — предупреждение, 1.76.0); support — сообщение «Поддержки Торганы» (видят оба);
    /// kind "sys" — строка посередине («Вы позвали поддержку», note — причина).
    var risk: MessageRisk? = nil
    var links: [String]? = nil
    var support: Bool? = nil
    var note: String? = nil
    var isSys: Bool { kind == "sys" }
    /// sending — летит; waiting — нет сети, уйдёт само, когда появится; failed — сервер не принял (нажать — повторить).
    enum SendState: String, Codable { case sending, waiting, failed }
}

struct ChatFile: Codable, Hashable { let url: String; let name: String; let size: Int }
/// Предупреждение под сообщением: k — link, card, prepay, messenger, code; text — что сказать человеку.
struct MessageRisk: Codable, Hashable { let k: String; let text: String }
/// Состояние чата: help — "wait" (поддержку позвали) или "in" (поддержка в чате); closed — чат закрыт модератором.
struct ChatSafety: Codable, Equatable {
    let help: String?
    let closed: String?
}
/// Правка сообщения, пришедшая при опросе (GET …?edits=).
struct MessageEdit: Codable, Hashable { let id: Int; let body: String; let editedAt: Double? }

struct ChatListing: Codable, Hashable {
    let id: Int
    let title: String
    let price: Int?
    let priceUnit: String?
    let status: String?
    let bargain: Bool?
    let delivery: Bool?
    let photo: String?
    let city: String?
}

struct ChatData: Codable {
    struct Conv: Codable { let id: Int; let role: String?; let staff: Bool?; let shop: ShopRef? }
    let conversation: Conv?
    let listing: ChatListing?
    let other: Person?
    let block: String?          // "me" — я заблокировал, "them" — меня
    let offers: [Offer]?
    let deal: DealState?        // «Сделка состоялась?» и отметки — ChatDeal.swift
    let safety: ChatSafety?     // 1.75.0: поддержка в чате, закрыт ли чат
    let readUpTo: Int?
    let typing: Bool?
    let messages: [Message]
    let edited: [MessageEdit]?
    let now: Double?
}

struct SentMessage: Codable { let message: Message; var question: SupportQuestion? = nil }   // question — вопрос в поддержку, куда оно ушло
struct OfferResult: Codable { let offers: [Offer]? }
/// Переписка с поддержкой — те же сообщения, что в обычном чате (без ответов и предложений цены).
struct SupportData: Codable { let messages: [Message]; var gone: [Int]? = nil; var question: SupportQuestion? = nil }   // gone — удалённые модератором: убираем с экрана
struct UploadResult: Codable { let file: String; let url: String? }
struct VideoStart: Codable { let file: String; let chunk: Int }
struct VideoPart: Codable { let received: Int?; let ready: Bool? }
