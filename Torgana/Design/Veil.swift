import SwiftUI

// Вуаль «Открываем Торгану» / «Переключаем на «…»»: та же загрузка, что при запуске (Design/BrandLoader.swift).
// Работа идёт под вуалью; закончилась — вуаль тает сразу, без минимального времени.

/// Вуаль поверх приложения. Показывает app.veil.
struct VeilOverlay: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ZStack {
            if let v = app.veil { BrandLoader(caption: v.title).id(v.id).transition(.opacity) }
        }
        .animation(.easeOut(duration: LoaderArc.fade), value: app.veil?.id)
        .allowsHitTesting(app.veil != nil)
    }
}

extension AppState {
    /// Показать вуаль на время work. title — подпись, если нужно сказать, что происходит (смена аккаунта).
    func withVeil(_ title: String? = nil, atLeast: Double = 0, _ work: @escaping @MainActor () async -> Void) async {
        let v = Veil(title: title)
        veil = v
        // Работа может ждать систему, которая не ответит никогда (хранилище кук WKWebView, Core/Timeout.swift):
        // тогда вуаль не держим дольше 30 с — работа доделается без неё.
        let from = Date()
        _ = await atMost(30) { await work() }
        // После входа (atLeast) — не мелькает: логотип и дуга успевают показаться.
        let left = atLeast - Date().timeIntervalSince(from)
        if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        if veil?.id == v.id { veil = nil }
    }
}
