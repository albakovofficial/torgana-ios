import Foundation

/// Правило пароля (сайт 1.82.0, решение владельца 14 декабря): не короче 8 символов, с заглавной буквой и цифрой.
/// Сервер проверяет то же самое при регистрации, сбросе и смене; войти со старым паролем можно, как раньше.
enum PasswordRule {
    static let hint = "Минимум 8 символов, заглавная буква и цифра"

    /// Чего не хватает (nil — пароль подходит).
    static func problem(_ p: String) -> String? {
        if p.count < 8 { return "Пароль — минимум 8 символов, заглавная буква и цифра" }
        var miss: [String] = []
        if p.rangeOfCharacter(from: .uppercaseLetters) == nil { miss.append("заглавная буква") }
        if p.rangeOfCharacter(from: .decimalDigits) == nil { miss.append("цифра") }
        return miss.isEmpty ? nil : "В пароле нужна " + miss.joined(separator: " и ")
    }
}
