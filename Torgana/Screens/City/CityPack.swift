import Foundation

/// Города, которые лежат в самом приложении (1.01.2027, владелец: «скачаем ее и установим, чтоб сразу все загрузилось»).
/// Файл на город (*.citypack) делает ci/city-pack/pack.py из открытой карты; внутри — те же квадраты, что CityCell, каждый сжат отдельно:
/// читаем с диска только нужный, целиком город в память не берём.
enum CityPack {
    private struct Place { let file: Int, at: Int, size: Int }
    private static let files: [Data] = (Bundle.main.urls(forResourcesWithExtension: "citypack", subdirectory: nil) ?? [])
        .compactMap { try? Data(contentsOf: $0, options: .alwaysMapped) }.filter { $0.prefix(4) == Data("TGC1".utf8) }
    /// Запись с номером −1 — город издалека; у файла их столько, сколько участков (Москва и Зеленоград).
    private static let (places, whole): ([CityCell: Place], [[(Place, CityCell)]]) = {
        var out: [CityCell: Place] = [:], far = files.map { _ in [(Place, CityCell)]() }
        for (f, d) in files.enumerated() {
            d.withUnsafeBytes { b in
                let count = Int(b.loadUnaligned(fromByteOffset: 4, as: UInt32.self)), body = 8 + count * 16
                for k in 0..<count {
                    let at = 8 + k * 16
                    let c = CityCell(i: Int(b.loadUnaligned(fromByteOffset: at, as: Int32.self)), j: Int(b.loadUnaligned(fromByteOffset: at + 4, as: Int32.self)))
                    let p = Place(file: f, at: body + Int(b.loadUnaligned(fromByteOffset: at + 8, as: UInt32.self)), size: Int(b.loadUnaligned(fromByteOffset: at + 12, as: UInt32.self)))
                    if c.i == -1 { far[f].append((p, c)) } else { out[c] = p }
                }
            }
        }
        return (out, far)
    }()

    static func pieces(_ cell: CityCell, grid: CityGrid) -> [CityPiece]? { places[cell].flatMap { open($0, cell, grid) } }

    /// Город издалека — если это место есть в каком-нибудь файле.
    static func far(_ cell: CityCell, grid: CityGrid) -> CityFar? {
        guard let p = places[cell] else { return nil }
        let all = whole[p.file].compactMap { open($0.0, $0.1, grid) }.flatMap { $0 }
        return all.isEmpty ? nil : CityFar(all)
    }

    private static func open(_ p: Place, _ cell: CityCell, _ grid: CityGrid) -> [CityPiece]? {
        let d = files[p.file], part = Data(d[(d.startIndex + p.at)..<(d.startIndex + p.at + p.size)])
        return (try? (part as NSData).decompressed(using: .zlib)).flatMap { read($0 as Data, cell, grid) }
    }

    /// Распакованный квадрат: словарь слов, затем предметы. Числа — короткие, точки — сдвигом от предыдущей, шаг полметра.
    /// Файл битый — nil: лучше спросить сервер, чем упасть.
    static func read(_ raw: Data, _ cell: CityCell, _ grid: CityGrid) -> [CityPiece]? {
        let b = [UInt8](raw)
        guard b.count > 4 else { return nil }
        let head = Int(b[0]) | Int(b[1]) << 8 | Int(b[2]) << 16 | Int(b[3]) << 24
        guard head >= 0, 4 + head <= b.count else { return nil }
        let words = String(decoding: b[4..<(4 + head)], as: UTF8.self).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var i = 4 + head, broken = false
        func byte() -> UInt8 { guard i < b.count else { broken = true; return 0 }; i += 1; return b[i - 1] }
        func number() -> Int {
            var n = 0, shift = 0
            while true {
                let x = Int(byte())
                n |= (x & 127) << shift
                if x < 128 || broken || shift > 56 { break }
                shift += 7
            }
            return (n >> 1) ^ -(n & 1)
        }
        func word() -> String { let k = number(); guard words.indices.contains(k) else { broken = true; return "" }; return words[k] }
        let stepLng = 1 / (2 * 111_320 * cos(cell.south * .pi / 180)), stepLat = 1 / (2 * 111_132.0)
        var out: [CityPiece] = []
        let count = number()
        for _ in 0..<max(0, count) {
            guard !broken, let kind = CityPiece.Kind(rawValue: byte()) else { return nil }
            let id = Int(byte())
            var tags: [String: String] = [:]
            for _ in 0..<byte() { let k = word(); tags[k] = word() }
            var lines: [(points: [Meters], inner: Bool)] = []
            for _ in 0..<max(0, number()) {
                let n = number()
                guard !broken, n >= 0, n / 2 <= b.count else { return nil }
                var x = 0, y = 0, p: [Meters] = []
                p.reserveCapacity(n / 2)
                for _ in 0..<(n / 2) { x += number(); y += number(); p.append(grid.meters(cell.south + Double(y) * stepLat, cell.west + Double(x) * stepLng)) }
                lines.append((p, n & 1 == 1))
            }
            out.append(CityPiece(id: id, kind: kind, tags: tags, lines: lines))
        }
        return broken ? nil : out
    }
}
