import SwiftUI

/// Запчасти (1.107.0, холст 17.12): номер детали с «Скопировать» и «Подходит: Toyota Camry · 2006–2011» со ссылкой
/// «Ещё для Camry» — отдельной карточкой над характеристиками (как сайт listing.js). Строки приходят в specs от сервера.
struct PartCard: View {
    static let keys: Set<String> = ["oem", "fits"]
    let oem: String?
    let fits: String?
    let brand: String?
    let model: String?
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState

    init?(_ l: Listing) {
        let s = l.specs ?? []
        oem = s.first { $0.key == "oem" }?.value
        fits = s.first { $0.key == "fits" }?.value
        if case .string(let b)? = l.attrs?["brand"] { brand = b } else { brand = nil }
        if case .string(let m)? = l.attrs?["model"] { model = m } else { model = nil }
        if oem == nil && fits == nil { return nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            if let oem {
                row(icon: "number", tint: T.accent, bg: T.accentSoft, caption: "Номер детали", value: oem, mono: true) {
                    Button { UIPasteboard.general.string = oem; Haptic.success(); app.show("Номер детали скопирован") } label: {
                        Label("Скопировать", systemImage: "doc.on.doc").font(.on(13, .bold)).labelStyle(TightLabel()).foregroundStyle(T.text)
                            .padding(.horizontal, 12).frame(height: 36).background(Capsule().fill(T.sunken))
                    }
                    .buttonStyle(.plain)
                }
            }
            if oem != nil && fits != nil { T.line.frame(height: 1).padding(.vertical, 10) }
            if let fits {
                row(icon: "car.fill", tint: T.good, bg: T.goodSoft, caption: "Подходит", value: fits, mono: false) {
                    if let b = brand {
                        Button {
                            var q = SearchQuery(); q.category = "transport"; q.sub = "parts"; q.attrs["brand"] = b; q.q = model ?? ""
                            nav.push(.search(q))
                        } label: { Text("Ещё для \(model ?? b) ›").font(.on(13, .bold)).foregroundStyle(T.accent).lineLimit(1) }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raised).shadow(color: Color(hex: 0x8A8378).opacity(0.08), radius: 12, y: 6))
    }

    private func row<A: View>(icon: String, tint: Color, bg: Color, caption: String, value: String, mono: Bool, @ViewBuilder _ accessory: () -> A) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
                .frame(width: 38, height: 38).background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(bg))
            VStack(alignment: .leading, spacing: 1) {
                Text(caption).font(.on(12.5)).foregroundStyle(T.muted)
                Text(value).font(mono ? .system(size: 17, weight: .bold, design: .monospaced) : .on(16, .bold)).foregroundStyle(T.text)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            accessory()
        }
    }
}
