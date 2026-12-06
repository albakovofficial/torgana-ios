import XCTest

/// Аудит доступности Xcode (VoiceOver-подписи, контраст, обрезанный текст при крупном шрифте, размер касаний)
/// по главным экранам — обычным шрифтом и самым крупным, который поддерживает приложение.
/// Нужен демо-сервер (ci/demo-server.js, CI запускает его сам). Находки печатаются в журнал строками «AUDIT …»;
/// тест от них не падает — их разбирает человек (часть находок аудита — ложные, например контраст на фото).
final class AccessibilityAudit: XCTestCase {
    private let routes = ["/", "/l/5", "/search?q=%D0%B0", "/favorites", "/messages", "/messages/1", "/profile",
                          "/new", "/u/2", "/profile/settings#sf", "/profile/business", "/page/help", "/login"]

    private let kinds: [(String, XCUIAccessibilityAuditType)] = [
        ("description", .sufficientElementDescription), ("clipped", .textClipped), ("dynamicType", .dynamicType),
        ("contrast", .contrast), ("hitRegion", .hitRegion), ("trait", .trait), ("detection", .elementDetection)]

    @MainActor
    func testMainScreens() throws {
        for big in [false, true] {
            for r in routes {
                let app = XCUIApplication()
                app.launchArguments = ["-base", "http://127.0.0.1:8787", "-route", r]
                if big { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXL"] }
                app.launch()
                sleep(r == "/login" ? 7 : 6)
                // По одному виду проверки: весь аудит сразу на медленном Mac CI не укладывается в отведённое время.
                for kind in kinds {
                    do {
                        try app.performAccessibilityAudit(for: kind.1) { issue in
                            let el = issue.element.map { "\($0.elementType.rawValue) «\($0.label.prefix(60))» \($0.identifier)" } ?? "—"
                            print("AUDIT \(big ? "XXL" : "std") \(r) | \(kind.0) | \(issue.compactDescription) | \(el)")
                            return true
                        }
                    } catch {
                        print("AUDIT-SKIPPED \(big ? "XXL" : "std") \(r) | \(kind.0) | \(error.localizedDescription)")
                    }
                }
                app.terminate()
            }
        }
    }
}
