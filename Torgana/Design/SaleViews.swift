import SwiftUI

// Скидка магазина (сайт 1.95.0, lib/sale.js, assets/js/sale.js): цена со скидкой — коралловая, старая зачёркнута
// «от руки» (OldPrice), плашка «−N%» со значком-печатью. На странице объявления — справа, в прозрачной обводке-переливе
// (выбор владельца 14.12); на фото в ленте — коралловая.

/// Скидка из ответа сервера: процент, до какого времени (мс), цена со скидкой.
struct Sale: Codable, Hashable, Sendable {
    let pct: Int
    let until: Double
    let price: Int

    static func cut(_ p: Int, _ pct: Int) -> Int { Int((Double(p) * Double(100 - pct) / 100).rounded()) }
    /// «31 декабря» — до какого дня (по Москве, как на сайте).
    var untilText: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU"); f.timeZone = TimeZone(identifier: "Europe/Moscow"); f.dateFormat = "d MMMM"
        return f.string(from: Date(timeIntervalSince1970: until / 1000))
    }
}

extension T {
    /// Цена со скидкой (сайт --sale).
    static let sale = Color.dyn(0xE8473B, 0xFF7B70)
    static var saleGradient: LinearGradient { LinearGradient(colors: [Color(hex: 0xFF7A6E), Color(hex: 0xFF5A4E)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    static var logoGradient: LinearGradient { LinearGradient(colors: [Color(hex: 0x3B6CFF), Color(hex: 0x8A63F2), Color(hex: 0xFF5A4E)], startPoint: .topLeading, endPoint: .bottomTrailing) }
}

/// Значок скидки: зубчатая печать со знаком % (тот же рисунок, что у сайта, icons.js «sale»).
struct SaleSeal: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 24
        let cx = r.midX, cy = r.midY
        var pts: [CGPoint] = []
        for i in 0..<24 {
            let a = Double.pi * Double(i) / 12 - Double.pi / 2
            let rr = (i % 2 == 0 ? 10.2 : 8.4) * s
            pts.append(CGPoint(x: cx + rr * cos(a), y: cy + rr * sin(a)))
        }
        let mid = { (p: CGPoint, q: CGPoint) in CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2) }
        var p = Path()
        p.move(to: mid(pts[23], pts[0]))
        for i in 0..<24 { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % 24]), control: pts[i]) }
        p.closeSubpath()
        let o = CGPoint(x: cx - 12 * s, y: cy - 12 * s)
        p.move(to: CGPoint(x: o.x + 9 * s, y: o.y + 15 * s)); p.addLine(to: CGPoint(x: o.x + 15 * s, y: o.y + 9 * s))
        p.addEllipse(in: CGRect(x: o.x + 8.6 * s, y: o.y + 8.6 * s, width: 1.4 * s, height: 1.4 * s))
        p.addEllipse(in: CGRect(x: o.x + 14 * s, y: o.y + 14 * s, width: 1.4 * s, height: 1.4 * s))
        return p
    }
}

struct SaleIcon: View {
    var size: CGFloat = 17
    var color: Color = T.sale
    var body: some View {
        SaleSeal().stroke(color, style: StrokeStyle(lineWidth: size / 12 * 1.0 + 0.4, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
    }
}

/// «−20%» справа от цены на странице объявления: тонкая прозрачная обводка-перелив, без фона.
struct SaleChip: View {
    let sale: Sale
    var body: some View {
        HStack(spacing: 6) {
            SaleIcon(size: 17)
            Text("−\(sale.pct)%").font(.on(15, .heavy)).foregroundStyle(T.text)
        }
        .padding(.leading, 10).padding(.trailing, 12).frame(height: 34)
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(T.logoGradient, lineWidth: 1.5).opacity(0.35))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Скидка магазина \(sale.pct)% до \(sale.untilText)")
    }
}

/// «−20%» на фото в ленте и в «Моих объявлениях».
struct SaleBadge: View {
    let pct: Int
    var small = false
    var body: some View {
        HStack(spacing: 4) {
            SaleIcon(size: small ? 11 : 13, color: .white)
            Text("−\(pct)%").font(.on(small ? 11.5 : 12.5, .heavy))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, small ? 7 : 9).frame(height: small ? 22 : 26)
        .background(Capsule().fill(T.saleGradient))
        .accessibilityLabel("Скидка \(pct)%")
    }
}
