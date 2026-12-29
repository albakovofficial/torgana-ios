import SwiftUI

// Часть страницы объявления, которая есть и в профиле продавца, — галочка.

/// Галочка «Официальный аккаунт» / проверенный магазин — та же, что на сайте (verifiedSeal).
struct Verified: View {
    var size: CGFloat = 18
    var body: some View {
        Image("VerifiedSeal").resizable().frame(width: size, height: size)
            .accessibilityLabel("Подтверждённый аккаунт")
    }
}
