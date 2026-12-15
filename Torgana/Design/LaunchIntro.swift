import SwiftUI

// Заставка при запуске (15 декабря, вместо монеты): первый кадр — как экран запуска iOS (тот же фон), на нём
// загрузка Торганы «Открываем Торгану» (Design/BrandLoader.swift). Лента грузится под заставкой с первого кадра;
// заставка тает, когда первая страница ленты пришла (или не пришла — тогда на главной «Нет связи»),
// и только после полной заливки знака. Пока ленты нет — загрузка идёт по кругу. Только при запуске с нуля.
struct LaunchIntro: View {
    /// Остановленный кадр (снимки экрана: -introAt 0.6) — только в отладочной сборке.
    var frozenAt: Double?
    var finish: () -> Void

    @EnvironmentObject private var app: AppState
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var start = Date.now
    @State private var doneAt: Date?

    var body: some View {
        BrandLoader(text: "Открываем Торгану", start: start, doneAt: doneAt, backdropFadesIn: false) {
            Color("LaunchBackground").ignoresSafeArea()
        }
        .onAppear { if app.feedReady { doneAt = .now } }
        .onChange(of: app.feedReady) { _, ready in if ready, doneAt == nil { doneAt = .now } }
        .task(id: doneAt) {
            guard frozenAt == nil, let d = doneAt else { return }
            let end = LoaderTimeline.end(done: d.timeIntervalSince(start), reduced: reduce)
            let left = end - Date.now.timeIntervalSince(start)
            if left > 0 { try? await Task.sleep(for: .seconds(left)) }
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    /// Играть ли заставку при этом запуске. Снимки экрана и UI-тесты (-route) — без неё, кроме -introAt.
    static var plan: (play: Bool, frozenAt: Double?) {
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "introAt"), let t = Double(raw) { return (true, t) }
        if UserDefaults.standard.string(forKey: "route") != nil { return (false, nil) }
        #endif
        return (true, nil)
    }
}
