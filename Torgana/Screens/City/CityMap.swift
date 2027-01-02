import Foundation

/// Квадраты настоящей карты: из файла города в самом приложении (сразу, без сети), а где файла нет — с диска или с сервера.
/// Источник — сервер OpenStreetMap у VK Карт: он в России, открыт для любых
/// приложений. Отправляем ему только границы квадрата (около километра), не место человека.
actor CityMap {
    static let shared = CityMap()
    private static let server = URL(string: "https://maps.mail.ru/osm/tools/overpass/api/interpreter")!
    private static let keepDays = 30.0
    private let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 40
        c.httpMaximumConnectionsPerHost = 2   // сервер общий — больше двух запросов сразу не шлём
        c.httpAdditionalHeaders = ["User-Agent": "Torgana iOS (torgana.ru)"]
        return URLSession(configuration: c)
    }()
    private var folder: URL { URL.cachesDirectory.appending(path: "city3", directoryHint: .isDirectory) }

    /// Квадрат, готовый к рисованию; full — с объёмными домами.
    nonisolated func block(_ cell: CityCell, grid: CityGrid, clear: [Meters], radius: Float, full: Bool) async throws -> CityBuilt {
        let own = await Task.detached(priority: .userInitiated) { () -> CityBuilt? in
            CityPack.pieces(cell, grid: grid).map { CityBuilt(CityBlock(cell: cell, grid: grid, plan: CityPlan($0, cell: cell, grid: grid), clear: clear, radius: radius, full: full)) }
        }.value
        if let own { return own }
        let json = try await data(cell)
        return try await Task.detached(priority: .userInitiated) {
            CityBuilt(CityBlock(cell: cell, grid: grid, plan: try CityPlan(json: json, cell: cell, grid: grid), clear: clear, radius: radius, full: full))
        }.value
    }

    private func data(_ cell: CityCell) async throws -> Data {
        let file = folder.appending(path: "\(cell.key).json")
        if let at = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
           -at.timeIntervalSinceNow < Self.keepDays * 86_400, let d = try? Data(contentsOf: file) { return d }
        var last: Error = URLError(.badServerResponse)
        // Общий сервер в часы пик отвечает «занято» сразу — спрашиваем ещё, но не чаще раза в пару секунд.
        for n in 0..<5 {
            if n > 0 { try await Task.sleep(for: .seconds(Double(n) * 1.5)) }
            do {
                let d = try await load(cell)
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? d.write(to: file, options: .atomic)
                return d
            } catch {
                if error.isCancellation { throw error }
                last = error
            }
        }
        if let old = try? Data(contentsOf: file) { return old }   // сети нет — прежние дома лучше пустоты
        throw last
    }

    private func load(_ cell: CityCell) async throws -> Data {
        var r = URLRequest(url: Self.server)
        r.httpMethod = "POST"
        r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        r.httpBody = Data(("data=" + (cell.query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")).utf8)
        let (d, res) = try await session.data(for: r)
        // Ответ без домов из-за перегрузки сервера приходит с кодом 200 и словом remark — такой не храним.
        guard (res as? HTTPURLResponse)?.statusCode == 200, d.first == UInt8(ascii: "{"), d.suffix(400).range(of: Data("\"remark\"".utf8)) == nil else { throw URLError(.badServerResponse) }
        return d
    }
}

/// Квадрат, который осталось только поставить на сцену: детали собраны, лишнее отброшено.
struct CityBuilt: Sendable {
    let cell: CityCell, full: Bool, shapes: CityShapes
    let streets: [CityStreet], signs: [CitySign], bulks: [SIMD4<Float>]

    init(_ b: CityBlock) {
        (cell, full, streets, signs, bulks) = (b.cell, b.full, b.streets, b.signs, b.bulks)
        shapes = CityShapes(b)
    }
}
