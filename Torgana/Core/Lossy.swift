import Foundation

/// Список, в котором одна непонятная запись не ломает весь ответ: её пропускаем, остальные показываем.
/// Для второстепенных списков экрана (платежи, продвижения), где лучше показать неполное, чем «Не загрузилось».
struct LossyList<Element: Decodable>: Decodable {
    let items: [Element]

    init(from decoder: Decoder) throws {
        var c = try decoder.unkeyedContainer()
        var out: [Element] = []
        while !c.isAtEnd {
            if let v = try? c.decode(Element.self) { out.append(v) }
            else { _ = try? c.decode(JSONValue.self) }   // пропустить запись, чтобы идти дальше
        }
        items = out
    }
}

extension KeyedDecodingContainer {
    /// Необязательный блок: нет его или он не того вида — nil, а не ошибка всего ответа.
    func lenient<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? { (try? decodeIfPresent(type, forKey: key)) ?? nil }

    /// Второстепенный список: нет — пусто, плохие записи пропущены.
    func lossy<T: Decodable>(_ type: T.Type, forKey key: Key) -> [T] { lenient(LossyList<T>.self, forKey: key)?.items ?? [] }
}
