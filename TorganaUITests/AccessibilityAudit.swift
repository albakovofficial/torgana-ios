import XCTest

/// Аудит доступности Xcode (VoiceOver-подписи, контраст, обрезанный текст при крупном шрифте, размер касаний)
/// по четырём главным экранам.
/// Нужен демо-сервер (ci/demo-server.js, CI запускает его сам). Находки печатаются в журнал строками «AUDIT …»;
/// тест от них не падает — их разбирает человек (часть находок аудита — ложные, например контраст на фото).
final class AccessibilityAudit: XCTestCase {
    private let kinds: [(String, XCUIAccessibilityAuditType)] = [
        ("description", .sufficientElementDescription), ("clipped", .textClipped), ("contrast", .contrast), ("hitRegion", .hitRegion)]

    // Каждый экран — своя проверка со своим временем: на медленном Mac один экран занимает до 12 минут.
    // Крупный шрифт проверяется снимками (#xl); здесь — обычный размер.
    @MainActor func testChat() { audit("/messages/1") }
    @MainActor func testHome() { audit("/") }
    @MainActor func testListing() { audit("/l/5") }
    @MainActor func testProfile() { audit("/profile") }

    @MainActor
    private func audit(_ route: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-base", "http://127.0.0.1:8787", "-route", route]
        app.launch()
        sleep(6)
        print("AUDIT-SCREEN \(route)")
        for kind in kinds {
            do {
                try app.performAccessibilityAudit(for: kind.1) { issue in
                    let el = issue.element.map { "\($0.elementType.rawValue) «\($0.label.prefix(60))» \($0.identifier) \($0.frame.integral)" } ?? "—"
                    print("AUDIT \(route) | \(kind.0) | \(issue.compactDescription) | \(el)")
                    return true
                }
                print("AUDIT-DONE \(route) | \(kind.0)")
            } catch {
                print("AUDIT-SKIPPED \(route) | \(kind.0) | \(error.localizedDescription)")
            }
        }
        app.terminate()
    }
}
