import SwiftUI

/// Подсказка цены при подаче (сайт 1.108.0, price-hint.js; холст 17.12): шкала похожих — обычная цена (lo–hi),
/// середина и цена продавца, под ней — оценка. Сервер: GET /api/price-hint (от пяти похожих). Цену можно ставить любую.
struct PriceHint: Decodable, Equatable {
    let hint: Int?
    let count: Int?
    let lo: Int?
    let hi: Int?
    /// Сколько из похожих — уже проданные (сайт 1.119.0: проданные за полгода весят вдвое — это реальные цены сделок).
    var sold: Int? = nil

    enum Tone { case good, high, low }

    /// Оценка цены — как verdict() сайта.
    func verdict(_ price: Int?) -> (tone: Tone, text: String) {
        guard let h = hint, let lo, let hi else { return (.good, "") }
        guard let p = price, p > 0 else { return (.good, "Обычно продаются за \(Fmt.price(lo)) – \(Fmt.price(hi))") }
        if Double(p) < Double(h) * 0.5 { return (.low, "Намного дешевле похожих — покупатели могут не поверить. Проверьте, нет ли опечатки.") }
        if p > h * 2 { return (.low, "Намного дороже похожих — проверьте, нет ли лишнего нуля.") }
        if p < lo { return (.good, "Дешевле большинства похожих — продадите быстрее.") }
        if p > hi { return (.high, "Дороже большинства похожих — покупатели будут торговаться.") }
        return (.good, "Хорошая цена: в середине похожих. Такие продаются быстрее всего.")
    }

    /// Положение на шкале 0…1: полоса lo–hi посередине, по краям — запас (scaleOf сайта).
    func pos(_ v: Int) -> CGFloat {
        guard let h = hint, let lo, let hi else { return 0.5 }
        let span = Double(max(hi - lo, Int((Double(h) * 0.3).rounded())))
        let min = Swift.max(0, Double(lo) - span * 0.45), max = Double(hi) + span * 0.45
        return CGFloat(Swift.min(1, Swift.max(0, (Double(v) - min) / (max - min))))
    }
}

struct EditorPriceHintView: View {
    let h: PriceHint
    let price: Int?
    let use: (Int) -> Void

    var body: some View {
        let v = h.verdict(price)
        let fg: Color = v.tone == .low ? T.hot : v.tone == .high ? T.warn : T.good
        let bg: Color = v.tone == .low ? T.dangerSoft : v.tone == .high ? T.warnSoft : T.goodSoft
        VStack(alignment: .leading, spacing: 10) {
            Text("Похожие на Торгане — \(h.count ?? 0) \(Fmt.plural(h.count ?? 0, "объявление", "объявления", "объявлений"))\((h.sold ?? 0) > 0 ? ", из них \(h.sold ?? 0) продано" : "")")
                .font(.on(13)).foregroundStyle(T.muted)
            scale(low: v.tone == .low)
            HStack {
                Text(Fmt.price(h.lo)).frame(maxWidth: .infinity, alignment: .leading)
                Text("обычно \(Fmt.price(h.hint))").font(.on(12, .bold)).foregroundStyle(T.good).frame(maxWidth: .infinity)
                Text(Fmt.price(h.hi)).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.on(12)).foregroundStyle(T.muted).lineLimit(1).minimumScaleFactor(0.8)
            Text(v.text).font(.on(13.5, .semibold)).foregroundStyle(fg).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 10).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(bg))
            if let p = price, p > 0, let mid = h.hint, abs(Double(p - mid)) / Double(mid) > 0.15 {
                Button("Поставить \(Fmt.price(mid))") { use(mid) }.buttonStyle(TButton(kind: .soft, height: 38, full: false))
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.raised))
        .accessibilityElement(children: .combine)
    }

    private func scale(low: Bool) -> some View {
        GeometryReader { g in
            let w = g.size.width
            let a = h.pos(h.lo ?? 0) * w, b = h.pos(h.hi ?? 0) * w
            ZStack(alignment: .leading) {
                Capsule().fill(T.dangerSoft).frame(height: 10)
                Rectangle().fill(T.goodSoft).frame(width: max(0, b - a), height: 10).offset(x: a)
                Rectangle().fill(T.good).frame(width: 2, height: 18).offset(x: h.pos(h.hint ?? 0) * w - 1)
                if let p = price, p > 0 {
                    Circle().fill(low ? T.hot : T.accentFill).frame(width: 22, height: 22)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 4))
                        .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
                        .offset(x: h.pos(p) * w - 11)
                }
            }
            .frame(height: 28)
        }
        .frame(height: 28)
    }
}
