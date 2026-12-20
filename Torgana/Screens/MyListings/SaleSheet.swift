import SwiftUI

// «Скидка на товар» (сайт 1.95.0, openSale в assets/js/sale.js): тариф «Магазин» или «Магазин Про» ставит скидку
// на своё объявление — 5/10/15/20/30/50% или своя (1–90) и день, до которого она действует (не дальше 90 дней).
struct SaleSheet: View {
    let l: MyListing
    let done: (Sale?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pct: Int
    @State private var own = ""
    @State private var until: Date
    @State private var busy = false
    @State private var error: String?
    private static let pcts = [5, 10, 15, 20, 30, 50]

    init(l: MyListing, done: @escaping (Sale?) -> Void) {
        self.l = l; self.done = done
        _pct = State(initialValue: l.sale?.pct ?? 20)
        _own = State(initialValue: l.sale.map { Self.pcts.contains($0.pct) ? "" : String($0.pct) } ?? "")
        _until = State(initialValue: l.sale.map { Date(timeIntervalSince1970: $0.until / 1000) } ?? Date().addingTimeInterval(7 * 86_400))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Скидка на товар").font(.on(22, .heavy)).foregroundStyle(T.text)
                Text("Покупатели увидят плашку «−%» и зачёркнутую старую цену. Скидка снимется сама в выбранный день.")
                    .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 8) {
                    ForEach(Self.pcts, id: \.self) { p in
                        Button { pct = p; own = ""; Haptic.select() } label: { chipLabel("\(p)%", on: pct == p && own.isEmpty) }.buttonStyle(.plain)
                    }
                    HStack(spacing: 6) {
                        Text("Своя").font(.on(15, .bold))
                        TextField("%", text: $own).keyboardType(.numberPad).multilineTextAlignment(.center)
                            .font(.on(14, .semibold)).frame(width: 44, height: 28)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(T.raised))
                            .onChange(of: own) { _, v in if let n = Int(v.filter(\.isNumber)), (1...90).contains(n) { pct = n } }
                    }
                    .foregroundStyle(!own.isEmpty ? .white : T.text)
                    .padding(.horizontal, 14).frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(!own.isEmpty ? AnyShapeStyle(T.saleGradient) : AnyShapeStyle(T.surface)))
                }
                row {
                    DatePicker("До какого дня", selection: $until, in: Date()...Date().addingTimeInterval(90 * 86_400), displayedComponents: .date)
                        .font(.on(14)).environment(\.locale, Locale(identifier: "ru_RU"))
                }
                row {
                    Text("Цена со скидкой").font(.on(14)).foregroundStyle(T.text)
                    Spacer()
                    if let p = l.price {
                        Text(Fmt.price(Sale.cut(p, pct), unit: l.priceUnit)).font(.on(18, .heavy)).foregroundStyle(T.sale)
                        OldPrice(text: Fmt.price(p, unit: l.priceUnit), size: 13)
                    }
                }
                if let error { Text(error).font(.on(13.5)).foregroundStyle(T.danger) }
                Button { Task { await save(on: true) } } label: { Text(l.sale == nil ? "Поставить скидку" : "Сохранить") }
                    .buttonStyle(TButton(kind: .accent, height: 52)).disabled(busy)
                if l.sale != nil {
                    Button { Task { await save(on: false) } } label: { Text("Снять скидку") }
                        .buttonStyle(TButton(kind: .tint, height: 50)).disabled(busy)
                }
            }
            .padding(20)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func chipLabel(_ t: String, on: Bool) -> some View {
        Text(t).font(.on(15, .bold)).foregroundStyle(on ? .white : T.text)
            .padding(.horizontal, 15).frame(height: 40)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(on ? AnyShapeStyle(T.saleGradient) : AnyShapeStyle(T.surface)))
    }

    private func row<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        HStack(spacing: 8) { c() }
            .padding(.horizontal, 14).frame(minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
    }

    private func save(on: Bool) async {
        struct Body: Encodable { let pct: Int; let until: String }
        struct Res: Decodable { let sale: Sale? }
        busy = true; defer { busy = false }
        do {
            let r: Res
            if on {
                let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Moscow"); f.dateFormat = "yyyy-MM-dd"
                r = try await API.shared.send("PUT", "/api/listings/\(l.id)/sale", body: Body(pct: pct, until: f.string(from: until)))
            } else {
                r = try await API.shared.send("DELETE", "/api/listings/\(l.id)/sale", body: Optional<[String: String]>.none)
            }
            Haptic.success()
            AppState.shared.show(r.sale.map { "Скидка −\($0.pct)% до \($0.untilText)" } ?? "Скидка снята")
            done(r.sale); dismiss()
        } catch { self.error = error.localizedDescription }
    }
}
