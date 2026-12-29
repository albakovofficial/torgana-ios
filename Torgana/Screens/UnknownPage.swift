import SwiftUI

/// Адрес, которого эта версия приложения не знает: раздел появился на сайте позже или в ссылке опечатка.
struct UnknownPage: View {
    let path: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Торгана")
                EmptyState(icon: "link", title: "Этой страницы нет в приложении",
                           text: "Обновите приложение в App Store или откройте страницу на сайте.", button: "Открыть на сайте") {
                    UIApplication.shared.open(API.shared.url(path))
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
    }
}
