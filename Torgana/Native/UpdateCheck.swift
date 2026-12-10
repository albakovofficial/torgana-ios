import SwiftUI
import UIKit

// Обновление из App Store (решение владельца 10 декабря): после каждого выпуска — если в App Store версия новее
// установленной, поверх всего экран «Пора обновиться» с одной кнопкой (Screens/Update/UpdateView.swift).
// Версию берём у Apple (iTunes Lookup по bundle id); обновление, которое этот iPhone поставить не может
// (нужна новее iOS), не показываем. Проверяем при запуске и каждый раз, когда приложение снова открыли.
@MainActor
final class UpdateCheck: ObservableObject {
    static let shared = UpdateCheck()

    /// Новая версия в App Store: номер и страница Торганы; есть — показываем экран.
    struct Release: Equatable { let version: String; let url: URL }
    @Published private(set) var release: Release?

    private init() {}

    func check() async {
        #if DEBUG
        // Снимки экранов: -update YES
        if UserDefaults.standard.bool(forKey: "update"), let u = URL(string: "https://apps.apple.com/ru/app/torgana") { release = Release(version: "1.3", url: u); return }
        #endif
        guard let id = Bundle.main.bundleIdentifier,
              let installed = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String,
              var url = URLComponents(string: "https://itunes.apple.com/lookup") else { return }
        // t — чтобы не получить ответ из кэша, пока Apple раздаёт новую версию.
        url.queryItems = [.init(name: "bundleId", value: id), .init(name: "country", value: "ru"),
                          .init(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
        guard let lookup = url.url else { return }
        var req = URLRequest(url: lookup, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        req.httpMethod = "GET"
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let app = (try? JSONDecoder().decode(Lookup.self, from: data))?.results.first else { return }   // нет сети — не мешаем
        let fits = app.minimumOsVersion.map { UIDevice.current.systemVersion.compare($0, options: .numeric) != .orderedAscending } ?? true
        release = Self.isNewer(app.version, than: installed) && fits ? URL(string: app.trackViewUrl).map { Release(version: app.version, url: $0) } : nil
    }

    /// «1.10» новее «1.9»: сравнение по числам.
    nonisolated static func isNewer(_ store: String, than installed: String) -> Bool {
        store.compare(installed, options: .numeric) == .orderedDescending
    }

    private struct Lookup: Decodable {
        let results: [Item]
        struct Item: Decodable {
            let version: String
            let trackViewUrl: String
            let minimumOsVersion: String?
        }
    }
}
