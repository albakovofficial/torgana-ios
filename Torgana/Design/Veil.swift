import SwiftUI

// Вуаль «Входим в аккаунт» / «Переключаем на «…»» (15 декабря, вместо шара-монеты): экран размывается и светлеет,
// по центру — загрузка Торганы (Design/BrandLoader.swift). Работа идёт под вуалью; вуаль уходит, когда работа
// закончилась и знак закрасился целиком — пока работы нет, загрузка идёт по кругу.

/// Вуаль поверх приложения. Показывает app.veil.
struct VeilOverlay: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        ZStack {
            if let v = app.veil {
                BrandLoader(text: v.title, start: v.start, doneAt: v.doneAt) {
                    ZStack {
                        Rectangle().fill(.ultraThinMaterial)
                        T.bg.opacity(0.45)
                    }
                    .ignoresSafeArea()
                }
                .id(v.id)
            }
        }
        .allowsHitTesting(app.veil != nil)
    }
}

extension AppState {
    /// Показать вуаль на время work и убрать, когда знак закрасился целиком и растаял.
    func withVeil(_ title: String = "Входим в аккаунт", _ work: @escaping @MainActor () async -> Void) async {
        let v = Veil(title: title)
        veil = v
        // Работа может ждать систему, которая не ответит никогда (хранилище кук WKWebView, Core/Timeout.swift):
        // тогда вуаль не держим дольше 30 с — работа доделается без неё.
        _ = await atMost(30) { await work() }
        guard veil?.id == v.id else { return }
        let done = Date.now
        veil?.doneAt = done
        let end = LoaderTimeline.end(done: done.timeIntervalSince(v.start), reduced: UIAccessibility.isReduceMotionEnabled)
        let left = end - Date.now.timeIntervalSince(v.start)
        if left > 0 { try? await Task.sleep(for: .seconds(left)) }
        if veil?.id == v.id { veil = nil }
    }
}
