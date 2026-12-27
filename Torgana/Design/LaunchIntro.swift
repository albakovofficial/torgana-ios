import SwiftUI

// Заставка при запуске: продолжение системного экрана запуска — логотип на том же месте, внизу крутится дуга
// (Design/BrandLoader.swift). Лента грузится под ней с первого кадра; пришла (или нет связи) — заставка тает сразу,
// без задержек и без минимального времени. Есть лента с прошлого раза (Kept) — тает на первом же кадре; сервер молчит
// 4 секунды — тоже: под ней уже главная, лента догрузится на месте. Только при запуске с нуля.
struct LaunchIntro: View {
    /// Остановленный кадр (снимки экрана: -introAt 0.6) — только в отладочной сборке.
    var frozenAt: Double?
    var finish: () -> Void

    @EnvironmentObject private var app: AppState
    @State private var gone = false

    var body: some View {
        BrandLoader()
            .opacity(gone ? 0 : 1)
            .allowsHitTesting(!gone)
            .onAppear { if app.feedReady { leave() } }
            .onChange(of: app.feedReady) { _, ready in if ready { leave() } }
            .task { try? await Task.sleep(for: .seconds(4)); leave() }
    }

    private func leave() {
        guard frozenAt == nil, !gone else { return }
        withAnimation(.easeOut(duration: LoaderArc.fade)) { gone = true } completion: { finish() }
    }

    /// Играть ли заставку при этом запуске. Снимки экрана и UI-тесты (-route) — без неё, кроме -introAt и -intro YES.
    static var plan: (play: Bool, frozenAt: Double?) {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "introAt"), let t = Double(raw) { return (true, t) }
        if UserDefaults.standard.string(forKey: "route") != nil && !UserDefaults.standard.bool(forKey: "intro") { return (false, nil) }
        #endif
        return (true, nil)
    }
}
