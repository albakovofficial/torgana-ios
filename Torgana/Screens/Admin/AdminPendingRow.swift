import SwiftUI

// 16.12, модерация — вариант B (выбор владельца): «на проверке» — компактная строка с цветной полоской слева
// (красная — похоже на запрещённое, жёлтая — замечание автопроверки, зелёная — чисто), фото, название, цена, кто и откуда,
// причина одной строкой и три решения словами (26.12: по одним значкам было непонятно). Нажать на карточку — экран проверки.

enum AdminRisk {
    case bad, warn, ok
    var color: Color { switch self { case .bad: T.danger; case .warn: Color(hex: 0xE08A1E); case .ok: Color(hex: 0x1F8E5A) } }
    var ink: Color { switch self { case .bad: T.danger; case .warn: Color(hex: 0x9A5B00); case .ok: Color(hex: 0x1F8E5A) } }

    /// flags — разделы запрещённого через запятую ("" — ничего); checks — замечания автопроверки.
    static func of(flags: String?, checks: [String]) -> (AdminRisk, String) {
        if let f = flags?.trimmingCharacters(in: .whitespaces), !f.isEmpty { return (.bad, "Похоже на запрещённое: \(f)") }
        if !checks.isEmpty { return (.warn, checks.joined(separator: " · ")) }
        return (.ok, "Автопроверка ничего не нашла")
    }
}

/// Цвета решения — одни и те же в строке очереди и в панели экрана проверки.
enum AdminDecisionTone {
    static let reject = (fg: Color.dyn(0xB42318, 0xFF8A80), bg: Color.dyn(0xFCE4E1, 0x3A2023))
    static let fix = (fg: Color.dyn(0x8A5000, 0xF2B45C), bg: Color.dyn(0xFFF0D6, 0x3A2E1A))
    static let publish = (fg: Color.white, bg: Color.dyn(0x1F7F50, 0x24855A))
    /// Автопроверка нашла запрещённое — «Опубликовать» не зовёт нажать первой.
    static let publishRisky = (fg: Color.dyn(0x17603A, 0xA9E0BF), bg: Color.dyn(0xDDF1E4, 0x20382B))
}

struct AdminPendingRow: View {
    let id: Int
    let title: String
    let photo: String?
    let price: String
    let meta: String
    let flags: String?
    let checks: [String]
    /// 1.104.0: изменено продавцом после решения — «цена 3 500 ₽ → 2 900 ₽ · фото +2 · описание».
    var edited: String? = nil
    @Binding var ask: ReasonAsk?
    var reload: @MainActor () async -> Void
    @EnvironmentObject private var nav: Nav

    var body: some View {
        let (risk, why) = AdminRisk.of(flags: flags, checks: checks)
        VStack(alignment: .leading, spacing: 8) {
            Button { nav.push(.admin(.listing(id))) } label: {
                HStack(spacing: 12) {
                    RemoteImage(url: API.shared.media(photo)).frame(width: 72, height: 72)
                        .background(T.surface).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
                        if !price.isEmpty { Text(price).font(.on(14, .heavy)).foregroundStyle(T.text) }
                        Text(meta).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: risk == .ok ? "checkmark" : "exclamationmark.triangle").font(.system(size: 12, weight: .bold)).padding(.top, 2)
                Text(why).font(.on(12.5, .bold)).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(risk.ink)
            if let e = edited, !e.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Label("Изменено", systemImage: "pencil").labelStyle(TightLabel()).font(.on(12, .bold)).foregroundStyle(T.accent)
                        .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(T.accentSoft))
                    Text(e).font(.on(12.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                }
            }
            AdminDecisionButtons(id: id, risky: risk == .bad, ask: $ask, done: reload)
        }
        .padding(.leading, 14).padding(.trailing, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
        .overlay(alignment: .leading) {
            UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, style: .continuous).fill(risk.color).frame(width: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.07), radius: 12, y: 6)
    }
}

/// Три решения словами: «Опубликовать» на всю ширину, ниже «На исправление» и «Отклонить»; в панели экрана проверки — в один ряд.
struct AdminDecisionButtons: View {
    let id: Int
    var risky = false
    var inRow = false
    @Binding var ask: ReasonAsk?
    var done: @MainActor () async -> Void
    @State private var busy = false

    var body: some View {
        if inRow {
            ViewThatFits(in: .horizontal) { HStack(spacing: 6) { publish; fix; reject }; stack }
        } else { stack }
    }

    private var stack: some View {
        VStack(spacing: 8) { publish; HStack(spacing: 8) { fix; reject } }
    }

    private var publish: some View {
        pill("Опубликовать", risky ? AdminDecisionTone.publishRisky : AdminDecisionTone.publish) {
            busy = true
            Task { await AdminAct.post("/api/admin/listings/\(id)/restore", ok: "Опубликовано") { await done() }; busy = false }
        }
        .disabled(busy)
    }
    private var fix: some View { pill("На исправление", AdminDecisionTone.fix) { ask = AdminAsk.fix(id) } }
    private var reject: some View { pill("Отклонить", AdminDecisionTone.reject) { ask = AdminAsk.decline(id) } }

    private func pill(_ title: String, _ tone: (fg: Color, bg: Color), _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.on(14.5, .bold)).foregroundStyle(tone.fg).lineLimit(1).fixedSize()
                .padding(.horizontal, 8).frame(maxWidth: .infinity).frame(height: 46).background(Capsule().fill(tone.bg))
        }
        .buttonStyle(.plain)
    }
}

/// Панель решения внизу экрана проверки — те же три кнопки, что в строке очереди.
struct AdminDecisionBar: View {
    let id: Int
    var risky = false
    @Binding var ask: ReasonAsk?
    var done: @MainActor () async -> Void

    var body: some View {
        AdminDecisionButtons(id: id, risky: risky, inRow: true, ask: $ask, done: done)
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
            .background(.ultraThinMaterial)
            .overlay(alignment: .top) { T.line.frame(height: 1) }
    }
}
