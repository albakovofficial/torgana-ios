import SwiftUI
import UIKit
#if canImport(DeclaredAgeRange)
// Типы DeclaredAgeRange ещё не помечены Sendable (SDK iOS 26.2): без @preconcurrency Swift 6 не даёт звать их с главного потока.
@preconcurrency import DeclaredAgeRange
#endif

// Подтверждение возраста (США: Техас, Юта, Луизиана — законы App Store Accountability). Решение владельца 8 декабря:
// вариант C «18+». Кому спрашивать, решает iOS (isEligibleForAgeFeatures, iOS 26.2+) по Apple ID и месту — штат
// приложение само не определяет. Возраст передаёт Apple: только «18+» или младше, без даты рождения.
// Подтверждённый взрослый запоминается — второй раз не спрашиваем. Экраны — Screens/AgeGate/AgeGateView.swift.
@MainActor
final class AgeCheck: ObservableObject {
    static let shared = AgeCheck()

    enum Stage: String { case hidden, ask, checking, ok, declined, minor }
    @Published private(set) var stage: Stage = .hidden

    private static let adultKey = "ageAdult"

    private init() {}

    /// При запуске: нужен ли экран подтверждения.
    func start() async {
        #if DEBUG
        // Снимки экранов: -ageGate ask|ok|declined|minor
        if let raw = UserDefaults.standard.string(forKey: "ageGate"), let s = Stage(rawValue: raw) { stage = s; return }
        #endif
        guard !UserDefaults.standard.bool(forKey: Self.adultKey) else { return }
        #if canImport(DeclaredAgeRange)
        if #available(iOS 26.2, *), (try? await AgeRangeService.shared.isEligibleForAgeFeatures) == true { stage = .ask }
        #endif
    }

    /// «Продолжить» / «Поделиться возрастом» — окно Apple, затем итог.
    func request() async {
        #if canImport(DeclaredAgeRange)
        guard #available(iOS 26.0, *), let vc = UIApplication.shared.topController else { return }
        stage = .checking
        do {
            switch try await AgeRangeService.shared.requestAgeRange(ageGates: 18, in: vc) {
            case .sharing(let range) where (range.lowerBound ?? 0) >= 18:
                UserDefaults.standard.set(true, forKey: Self.adultKey)
                stage = .ok
            case .sharing:
                stage = .minor
            case .declinedSharing:
                stage = .declined
            @unknown default:
                stage = .declined
            }
        } catch {
            stage = .declined   // окно Apple не открылось — тот же экран с повтором
        }
        #endif
    }

    /// «Перейти к объявлениям».
    func finish() { stage = .hidden }
}
