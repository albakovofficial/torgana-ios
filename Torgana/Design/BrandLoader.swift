import SwiftUI

// Загрузка Торганы (26.12, по видео владельца; прежняя — знак с полоской — убрана): логотип по центру, внизу крутится
// дуга, которая то вытягивается почти в кольцо, то сжимается. Без единой задержки: данные пришли — загрузка тает сразу.
// Первый кадр — тот же, что системный экран запуска (LaunchLogo на LaunchBackground), поэтому логотип не прыгает.
// Где: запуск (LaunchIntro), вход и смена аккаунта (Veil).

/// Дуга по замеру видео: отметки каждые 0,1 с — начало дуги (оборот за 1,5 с) и её длина (круг за 6 с), в градусах.
enum LoaderArc {
    static let turn: [Double] = [318, 336, 354, 372, 390, 408, 426, 446, 495, 542, 588, 606, 624, 642, 660, 678]
    static let span: [Double] = [126, 135, 144, 153, 162, 172, 181, 190, 199, 209, 217, 227, 237, 246, 255, 263, 273, 282, 292, 301, 309, 320, 329, 324, 311, 281, 245, 213, 188, 167, 150, 136, 124, 114, 105, 96, 90, 83, 79, 73, 69, 67, 64, 61, 59, 56, 55, 54, 53, 52, 51, 51, 50, 61, 69, 79, 89, 98, 107, 117]
    /// За сколько загрузка тает.
    static let fade = 0.22

    static func at(_ t: Double) -> (start: Double, length: Double) {
        let u = max(0, t).truncatingRemainder(dividingBy: 1.5) * 10, i = min(14, Int(u))
        let v = max(0, t).truncatingRemainder(dividingBy: 6) * 10, j = min(59, Int(v))
        let a = turn[i] + (turn[i + 1] - turn[i]) * (u - Double(i))
        let b = span[j] + (span[(j + 1) % 60] - span[j]) * (v - Double(j))
        return (a + 6, b - 12)      // в замер вошли круглые концы линии
    }
}

/// Логотип, дуга и подпись (смена аккаунта). Прозрачностью управляет владелец.
struct BrandLoader: View {
    var caption: String?
    let start: Date

    /// Остановленный кадр для снимков экрана: -loaderAt 0.6 (вуаль) или -introAt 0.6 (заставка) — только в отладочной сборке.
    static var frozenAt: Double? {
        #if DEBUG
        for key in ["loaderAt", "introAt"] {
            if let raw = UserDefaults.standard.string(forKey: key), let t = Double(raw) { return t }
        }
        #endif
        return nil
    }

    var body: some View {
        let frozen = Self.frozenAt
        ZStack {
            Color("LaunchBackground")
            Image("LaunchLogo")
            VStack(spacing: 22) {
                Spacer()
                if let caption { Text(caption).font(.on(15, .semibold)).foregroundStyle(T.muted).multilineTextAlignment(.center).lineLimit(2).padding(.horizontal, 32) }
                TimelineView(.animation(paused: frozen != nil)) { ctx in
                    let a = LoaderArc.at(frozen ?? ctx.date.timeIntervalSince(start))
                    Circle().trim(from: 0, to: a.length / 360)
                        .stroke(T.text, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .frame(width: 32, height: 32)
                        .rotationEffect(.degrees(a.start - 90))
                }
                .frame(width: 36, height: 36)
                .padding(.bottom, 66)       // как на видео: середина дуги — 84 точки от низа экрана
            }
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption ?? "Открываем Торгану")
        .accessibilityAddTraits(.updatesFrequently)
    }
}
