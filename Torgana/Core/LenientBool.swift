import Foundation

// «Да/нет» из ответа сервера читаем терпимо: true/false, 0/1 и "1"/"true".
// 18.12: сервер прислал rejectFinal: 0 вместо false — и вся страница объявления не открывалась
// («Не удалось прочитать ответ сервера»). Теперь одно такое поле экран не роняет.
// Синтезированный Codable для полей `Bool?` вызывает decodeIfPresent(Bool.self, forKey:) — берётся этот вариант.
extension KeyedDecodingContainer {
    func decodeIfPresent(_ type: Bool.Type, forKey key: Key) throws -> Bool? {
        guard contains(key), (try? decodeNil(forKey: key)) == false else { return nil }
        if let b = try? decode(Bool.self, forKey: key) { return b }
        if let n = try? decode(Int.self, forKey: key) { return n != 0 }
        if let s = try? decode(String.self, forKey: key) { return ["1", "true", "yes"].contains(s.lowercased()) }
        return nil
    }
}
