import CryptoKit
import Foundation

// Последние ответы сервера на диске: при запуске разделы, профиль и лента — на экране с первого кадра, не дожидаясь сети
// (27.12: пока сервер не ответит, приложение стояло на заставке). Ответ пришёл — данные обновляются на месте.
// Папка Caches: iOS вправе её очистить, в резервную копию она не попадает. Старше недели — не показываем.
enum Kept {
    private static let week: TimeInterval = 7 * 86400
    private static let disk = DispatchQueue(label: "torgana.kept", qos: .utility)
    private static let dir: URL = {
        let d = URL.cachesDirectory.appending(path: "Kept", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }()

    static func read<R: Decodable>(_ path: String, _ query: [String: String] = [:], as type: R.Type = R.self) -> R? {
        let f = file(path, query)
        guard let at = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
              Date().timeIntervalSince(at) < week, let data = try? Data(contentsOf: f) else { return nil }
        return try? JSONDecoder().decode(R.self, from: data)
    }

    static func write(_ path: String, _ query: [String: String], _ data: Data) {
        let f = file(path, query)
        disk.async { try? data.write(to: f, options: .atomic) }
    }

    /// Вышли или сменили аккаунт — профиль прежнего человека на диске не нужен.
    static func forget(_ path: String) {
        let f = file(path, [:])
        disk.async { try? FileManager.default.removeItem(at: f) }
    }

    /// Имя файла — хеш адреса с параметрами: порядок параметров не важен, длина названия города — тоже.
    static func file(_ path: String, _ query: [String: String]) -> URL {
        let name = path + query.sorted { $0.key < $1.key }.map { "&\($0.key)=\($0.value)" }.joined()
        return dir.appending(path: SHA256.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined(), directoryHint: .notDirectory)
    }

    /// Для проверок: дождаться записи.
    static func flush() { disk.sync {} }
}
