import Foundation

/// Название улицы, положенное вдоль неё: середина, направление и сколько метров ровного места под ним.
struct CitySign: Sendable, Equatable {
    let text: String
    let at: Meters
    let dir: Meters
    let street: Float

    /// Высота букв на земле при обычном отдалении, метры.
    static let size: Float = 10.5
    var length: Float { Float(text.count) * Self.size * 0.56 }

    /// По квадрату: куски одной улицы соединяем, на ровных местах ставим название, не чаще раза в 320 метров.
    static func along(_ streets: [CityStreet], in lo: Meters, _ hi: Meters, scale k: Float = 1) -> [CitySign] {
        var byName: [String: [CityStreet]] = [:]
        for s in streets where s.width > 0 && s.rank < .yard { if let n = s.name { byName[n, default: []].append(s) } }
        var out: [CitySign] = []
        for (name, parts) in byName {
            let text = short(name), width = Float(22 - 3 * (parts.map(\.rank.rawValue).min() ?? 4))
            var own: [CitySign] = []
            let need: Float = (Float(text.count) * size * 0.56 + 8) * k, half = need / 2, straight = need * (k > 1 ? 0.97 : 0.985)
            for line in chains(parts.map(\.line)).sorted(by: { run($0) > run($1) }) {
                let total = run(line), middle = total / 2
                guard total > need else { continue }
                // От середины к краям: так название стоит посреди улицы, а не у перекрёстка.
                let steps: [Float] = stride(from: half, through: total - half, by: 12 * k).sorted { abs($0 - middle) < abs($1 - middle) }
                for s in steps {
                    let a = point(line, s - half), b = point(line, s + half), m = point(line, s), d = CityShape.length(b - a)
                    guard d > straight, m.x >= lo.x, m.x < hi.x, m.y >= lo.y, m.y < hi.y, !own.contains(where: { CityShape.length($0.at - m) < 320 * k }) else { continue }
                    own.append(CitySign(text: text, at: (a + b + m * 2) / 4, dir: CityShape.unit(b - a), street: width))
                }
            }
            out += own
        }
        return out.sorted { ($0.street, $1.text) > ($1.street, $0.text) }
    }

    /// Соседние квадраты дают одну улицу дважды, перекрёстки сводят две вместе: оставляем главные, остальные ждут.
    static func visible(_ all: [CitySign], scale k: Float = 1) -> [Bool] {
        let step: Float = 420 * k
        var shown: [SIMD2<Int32>: [CitySign]] = [:]
        return all.map { s in
            let c = SIMD2(Int32((s.at.x / step).rounded(.down)), Int32((s.at.y / step).rounded(.down)))
            for dx in Int32(-1)...1 {
                for dy in Int32(-1)...1 {
                    for o in shown[c &+ SIMD2(dx, dy)] ?? [] where CityShape.length(o.at - s.at) < (o.text == s.text ? 260 : (o.length + s.length) * 0.36) * k { return false }
                }
            }
            shown[c, default: []].append(s)
            return true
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
