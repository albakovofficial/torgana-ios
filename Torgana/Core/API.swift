import Foundation

/// Версия приложения («2.3») — для сервера и проверки обновлений.
enum AppInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0" }
}

// Связь с сервером torgana.ru — те же /api/…, что у сайта. Вход — кука сессии tg_sid (Session.swift).
struct APIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
    static let offline = APIError(status: 0, message: "Нет связи с сервером. Проверьте интернет.")
}

// Один слой ошибок для всех экранов: что показать человеку и что молча пропустить.
extension Error {
    /// Текст для человека: ответ сервера или «нет связи» (APIError) — как есть, иначе — запасной текст места.
    func userMessage(_ fallback: String = "Не получилось") -> String { (self as? APIError)?.message ?? fallback }
    /// Отмена — ушли с экрана или начали заново: это не ошибка, показывать нечего.
    /// Не дошло из-за сети (нет интернета, оборвалось): такое повторяют сами, когда сеть вернётся.
    var isOffline: Bool { (self as? APIError).map { $0.status == 0 && $0.message == APIError.offline.message } ?? false }
    var isCancellation: Bool { self is CancellationError || (self as? URLError)?.code == .cancelled }
}

// Без изменяемого состояния — один на всё приложение, с любого потока (Sendable).
final class API: Sendable {
    static let shared = API()
    let base: URL
    private let session: URLSession
    private var decoder: JSONDecoder { JSONDecoder() }

    private init() {
        base = Router.shared.baseURL
        let cfg = URLSessionConfiguration.default
        cfg.httpCookieStorage = HTTPCookieStorage.shared
        cfg.httpShouldSetCookies = true
        cfg.httpCookieAcceptPolicy = .always
        cfg.timeoutIntervalForRequest = 20
        // Сеть на телефоне пропадает на секунды (лифт, смена Wi-Fi на мобильную) — подождать её, а не сразу «нет связи».
        cfg.waitsForConnectivity = true
        cfg.timeoutIntervalForResource = 40
        // Соединений — как можно меньше: по HTTP/2 все запросы идут одним, а залп из многих фильтры провайдеров принимают
        // за VPN и замораживают связь (27.12). Картинки — своим соединением (ImageCache), чтобы не задерживать данные.
        cfg.httpMaximumConnectionsPerHost = 2
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpAdditionalHeaders = ["User-Agent": "TorganaApp/\(AppInfo.version) (iOS; native; popup)"]   // popup — эта версия показывает новость окном (GreetView)
        session = URLSession(configuration: cfg)
    }

    func url(_ path: String) -> URL { URL(string: path, relativeTo: base)?.absoluteURL ?? base }

    /// Полный адрес картинки: «/uploads/…» → https://torgana.ru/uploads/…
    func media(_ path: String?) -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return URL(string: path, relativeTo: base)?.absoluteURL
    }

    /// keep — запомнить ответ на диске: при следующем запуске экран покажет его сразу (Kept).
    func get<R: Decodable>(_ path: String, query: [String: String] = [:], keep: Bool = false, as type: R.Type = R.self) async throws -> R {
        try await send("GET", path, query: query, body: Optional<[String: String]>.none, keep: keep)
    }

    /// Файл с сервера как есть (выгрузка статистики в Excel).
    func data(_ path: String, query: [String: String] = [:]) async throws -> Data {
        var comps = URLComponents(url: url(path), resolvingAgainstBaseURL: true)!
        if !query.isEmpty { comps.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) } }
        guard Connectivity.isOnline else { throw APIError.offline }
        let (data, resp): (Data, URLResponse)
        do { (data, resp) = try await session.data(from: comps.url!) } catch { throw APIError.offline }
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else { throw APIError(status: status, message: "Не получилось скачать файл (\(status))") }
        return data
    }

    @discardableResult
    func post<R: Decodable, B: Encodable>(_ path: String, _ body: B, as type: R.Type = R.self) async throws -> R {
        try await send("POST", path, body: body)
    }

    @discardableResult
    func post(_ path: String) async throws -> JSONValue {
        try await send("POST", path, body: [String: String]())
    }

    /// Файл целиком в теле запроса (видео частями, документ) — тот же разбор ответа и ошибок.
    func upload<R: Decodable>(_ method: String, _ path: String, query: [String: String] = [:], data: Data, as type: R.Type = R.self) async throws -> R {
        try await send(method, path, query: query, body: Optional<[String: String]>.none, raw: data)
    }

    func send<R: Decodable, B: Encodable>(_ method: String, _ path: String, query: [String: String] = [:], body: B?, raw: Data? = nil, keep: Bool = false) async throws -> R {
        var comps = URLComponents(url: url(path), resolvingAgainstBaseURL: true)!
        if !query.isEmpty { comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) } }
        var req = URLRequest(url: comps.url!)
        req.httpMethod = method
        if method == "GET" { req.timeoutInterval = 12 }   // связь встала — раньше пробуем новым соединением
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONEncoder().encode(body)
        }
        if let raw {
            req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            req.httpBody = raw
            req.timeoutInterval = 180
        }
        #if DEBUG
        // Снимок скелетонов: запуск с -slow YES — данные экранов приходят через минуту (профиль и справочники — сразу).
        if method == "GET", UserDefaults.standard.bool(forKey: "slow"), !["/api/config", "/api/me"].contains(path) {
            try? await Task.sleep(nanoseconds: 60_000_000_000)
        }
        #endif
        // Сети нет совсем — сразу «Нет связи»: экран покажет это и повторит сам, когда сеть вернётся (Connectivity).
        // Короткие провалы при живой сети по-прежнему пережидает URLSession (waitsForConnectivity).
        guard Connectivity.isOnline else { throw APIError.offline }
        let data: Data, resp: URLResponse
        do {
            // Чтение (GET) не отменяется вместе с экраном: SwiftUI отменяет .task/.refreshable при перерисовке,
            // и раньше отменённый запрос показывался как «Нет связи с сервером». Плюс один повтор при обрыве связи
            // (после возврата приложения из фона первый запрос часто падает с «соединение потеряно»).
            if method == "GET" {
                let request = req
                let wait = Task { try await Task.sleep(for: .seconds(6)); Connectivity.slow(true) }
                defer { wait.cancel() }
                (data, resp) = try await Task.detached { [session] in
                    do { return try await session.data(for: request) } catch let e as URLError where API.retryable.contains(e.code) {
                        try await Task.sleep(nanoseconds: 600_000_000)
                        return try await session.data(for: request)
                    }
                }.value
            } else {
                (data, resp) = try await session.data(for: req)
            }
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError() // отменили сами (крестик загрузки) — не ошибка связи
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw APIError.offline
        }
        Connectivity.slow(false)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let why = try? decoder.decode(ErrorBody.self, from: data)
            // Модерация на этом телефоне ещё не подтверждена (или прошло 30 дней) — сразу экран с кодом, как на сайте.
            if status == 403, why?.device == true { await Nav.shared.askDevice() }
            throw APIError(status: status, message: why?.error ?? "Что-то пошло не так (\(status)). Попробуйте ещё раз.")
        }
        if R.self == JSONValue.self, data.isEmpty { return JSONValue.null as! R }
        do {
            let r = try decoder.decode(R.self, from: data)
            if keep { Kept.write(path, query, data) }
            return r
        } catch {
            #if DEBUG
            print("decode \(path):", error)
            #endif
            throw APIError(status: status, message: "Не удалось прочитать ответ сервера. Обновите приложение.")
        }
    }

    private struct ErrorBody: Decodable { let error: String?, device: Bool? }
    private static let retryable: Set<URLError.Code> = [.networkConnectionLost, .timedOut, .cannotConnectToHost, .dnsLookupFailed, .cannotFindHost, .notConnectedToInternet, .secureConnectionFailed]
}

// Любой JSON — для ответов, где нужно одно-два поля.
enum JSONValue: Codable, Hashable, Sendable {
    case null, bool(Bool), number(Double), string(String), array([JSONValue]), object([String: JSONValue])
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }
    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .null: try c.encodeNil()
        case .bool(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .string(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        }
    }
    subscript(key: String) -> JSONValue? { if case .object(let o) = self { return o[key] } else { return nil } }
    var int: Int? { if case .number(let n) = self { return Int(n) } else { return nil } }
    var bool: Bool? { if case .bool(let b) = self { return b } else { return nil } }
    var string: String? { if case .string(let s) = self { return s } else { return nil } }
}
