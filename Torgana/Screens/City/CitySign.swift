import Foundation

/// Название улицы, положенное вдоль неё: середина, направление и сколько метров ровного места под ним.
struct CitySign: Sendable, Equatable {
    let text: String
    let at: Meters
    let dir: Meters
    let street: Float

    /// Высота букв на земле при обычном отдалении, метры.
    static let size: Float = 9.5
    var length: Float { Float(text.count) * Self.size * 0.56 }

    /// По квадрату: куски одной улицы соединяем, на ровных местах ставим название, не чаще раза в 320 метров.
    static func along(_ streets: [CityStreet], in lo: Meters, _ hi: Meters) -> [CitySign] {
        var byName: [String: [CityStreet]] = [:]
        for s in streets where s.width > 0 && s.rank < .yard { if let n = s.name { byName[n, default: []].append(s) } }
        var out: [CitySign] = []
        for (name, parts) in byName {
            let text = short(name), width = Float(22 - 3 * (parts.map(\.rank.rawValue).min() ?? 4))
            var own: [CitySign] = []
            for line in chains(parts.map(\.line)).sorted(by: { run($0) > run($1) }) {
                let total = run(line), need = Float(text.count) * size * 0.56 + 8
                guard total > need else { continue }
                // От середины к краям: так название стоит посреди улицы, а не у перекрёстка.
                let steps = stride(from: need / 2, through: total - need / 2, by: 12).sorted { abs($0 - total / 2) < abs($1 - total / 2) }
                for s in steps {
                    let a = point(line, s - need / 2), b = point(line, s + need / 2), m = point(line, s), d = CityShape.length(b - a)
                    guard d > need * 0.985, m.x >= lo.x, m.x < hi.x, m.y >= lo.y, m.y < hi.y, !own.contains(where: { CityShape.length($0.at - m) < 320 }) else { continue }
                    own.append(CitySign(text: text, at: (a + b + m * 2) / 4, dir: CityShape.unit(b - a), street: width))
                }
            }
            out += own
        }
        return out.sorted { ($0.street, $1.text) > ($1.street, $0.text) }
    }

    /// Соседние квадраты дают одну улицу дважды, перекрёстки сводят две вместе: оставляем главные, остальные ждут.
    static func visible(_ all: [CitySign]) -> [Bool] {
        var shown: [CitySign] = []
        return all.map { s in
            let busy = shown.contains { o in
                let d = CityShape.length(o.at - s.at)
                return d < (o.text == s.text ? 260 : (o.length + s.length) * 0.36)
            }
            if !busy { shown.append(s) }
            return !busy
        }
    }

    /// «улица Пушкина» → «ул. Пушкина».
    static func short(_ s: String) -> String {
        let words = ["улица": "ул.", "переулок": "пер.", "проспект": "пр-т", "площадь": "пл.", "бульвар": "б-р", "набережная": "наб.", "шоссе": "ш.", "проезд": "пр-д", "тупик": "туп."]
        return s.split(separator: " ").map { words[$0.lowercased()] ?? String($0) }.joined(separator: " ")
    }

    private static func run(_ l: [Meters]) -> Float { zip(l, l.dropFirst()).reduce(0) { $0 + CityShape.length($1.1 - $1.0) } }

    private static func point(_ l: [Meters], _ s: Float) -> Meters {
        var left = s
        for (a, b) in zip(l, l.dropFirst()) {
            let d = CityShape.length(b - a)
            if left <= d, d > 0 { return a + (b - a) * (left / d) }
            left -= d
        }
        return l[l.count - 1]
    }

    private static func chains(_ parts: [[Meters]]) -> [[Meters]] {
        var left = parts, out: [[Meters]] = []
        let near = { (a: Meters, b: Meters) in CityShape.length(a - b) < 0.5 }
        while var line = left.popLast() {
            var grown = true
            while grown {
                grown = false
                for (i, p) in left.enumerated() {
                    let head = line[0], tail = line[line.count - 1]
                    if near(p[0], tail) { line += p.dropFirst() } else if near(p[p.count - 1], tail) { line += p.reversed().dropFirst() }
                    else if near(p[p.count - 1], head) { line = p + line.dropFirst() } else if near(p[0], head) { line = p.reversed() + line.dropFirst() } else { continue }
                    left.remove(at: i)
                    grown = true
                    break
                }
            }
            out.append(line)
        }
        return out
    }
}
