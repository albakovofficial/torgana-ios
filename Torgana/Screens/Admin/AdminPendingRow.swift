import SwiftUI

// 16.12, модерация — вариант B (выбор владельца): «на проверке» — компактная строка с цветной полоской слева
// (красная — похоже на запрещённое, жёлтая — замечание автопроверки, зелёная — чисто), фото, название, цена, кто и откуда,
// причина одной строкой и три круглые кнопки: ✕ отклонить, ✎ на исправление, ✓ опубликовать. «Открыть ›» — экран проверки.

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
    static let reject = (fg: Color(hex: 0xD23F33), bg: Color.dyn(0xFDECEA, 0x3A2023))
    static let fix = (fg: Color.dyn(0x9A5B00, 0xF2B45C), bg: Color.dyn(0xFFF4E0, 0x3A2E1A))
    static let publish = (fg: Color.dyn(0x1F8E5A, 0x5FD39A), bg: Color.dyn(0xE6F6EE, 0x1B3528))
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
    @State private var busy = false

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
            HStack(spacing: 8) {
                Button("Открыть ›") { nav.push(.admin(.listing(id))) }.font(.on(13.5, .bold)).foregroundStyle(T.accent).buttonStyle(.plain)
                Spacer(minLength: 0)
                circle("xmark", AdminDecisionTone.reject, "Отклонить") { ask = AdminAsk.decline(id) }
                circle("pencil", AdminDecisionTone.fix, "На исправление") { ask = AdminAsk.fix(id) }
                circle("checkmark", AdminDecisionTone.publish, "Опубликовать") {
                    busy = true
                    Task { await AdminAct.post("/api/admin/listings/\(id)/restore", ok: "Опубликовано") { await reload() }; busy = false }
                }
                .disabled(busy)
            }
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

    private func circle(_ icon: String, _ tone: (fg: Color, bg: Color), _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 15, weight: .bold)).foregroundStyle(tone.fg)
                .frame(width: 42, height: 42).background(Circle().fill(tone.bg))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Панель решения внизу экрана проверки: ✕ отклонить, «Исправить», «Опубликовать» — цвета как в строке очереди.
struct AdminDecisionBar: View {
    let id: Int
    @Binding var ask: ReasonAsk?
    var done: @MainActor () async -> Void
    @State private var busy = false

    var body: some View {
        HStack(spacing: 8) {
            Button { ask = AdminAsk.decline(id) } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(AdminDecisionTone.reject.fg)
                    .frame(width: 50, height: 50).background(Circle().fill(AdminDecisionTone.reject.bg))
            }
            .buttonStyle(.plain).accessibilityLabel("Отклонить")
            pill("Исправить", "pencil", AdminDecisionTone.fix, fixed: true) { ask = AdminAsk.fix(id) }
            pill("Опубликовать", "checkmark", AdminDecisionTone.publish) {
                busy = true
                Task { await AdminAct.post("/api/admin/listings/\(id)/restore", ok: "Опубликовано") { await done() }; busy = false }
            }
            .disabled(busy)   // без layoutPriority: «Опубликовать» забирала всю ширину и сплющивала «Исправить» в полоску (видео 17.12)
        }
        .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) { T.line.frame(height: 1) }
    }

    /// fixed — по ширине текста (видео и скриншот 17.12: «Исправить» сплющивалась в полоску), остальное место — «Опубликовать».
    private func pill(_ title: String, _ icon: String, _ tone: (fg: Color, bg: Color), fixed: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(.on(15.5, .bold)).foregroundStyle(tone.fg).labelStyle(TightLabel())
                .lineLimit(1).fixedSize()
                .padding(.horizontal, 18)
                .frame(maxWidth: fixed ? nil : .infinity).frame(height: 50).background(Capsule().fill(tone.bg))
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: fixed, vertical: false)
    }
}

/// 1.106.0: пачка от одного автора (видео владельца 17.12: десяток каталожных объявлений за час) — от 3 объявлений
/// на проверке. Карточка перед первым из них и одно решение на все: на исправление или отклонить (как на сайте).
struct AdminBatch: Hashable {
    static let min = 3
    let uid: Int
    let name: String
    let count: Int

    /// id первого объявления автора в списке → пачка.
    static func of(_ items: [(id: Int, uid: Int, name: String)]) -> [Int: AdminBatch] {
        var count: [Int: Int] = [:], first: [Int: (Int, String)] = [:]
        for i in items { count[i.uid, default: 0] += 1; if first[i.uid] == nil { first[i.uid] = (i.id, i.name) } }
        var out: [Int: AdminBatch] = [:]
        for (uid, n) in count where n >= min { if let f = first[uid] { out[f.0] = AdminBatch(uid: uid, name: f.1, count: n) } }
        return out
    }
}

struct AdminBatchCard: View {
    let batch: AdminBatch
    @Binding var ask: ReasonAsk?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "square.stack.3d.up.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color(red: 0.66, green: 0.42, blue: 0))
                    .frame(width: 34, height: 34).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color(red: 1, green: 0.957, blue: 0.875)))
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(batch.name) — \(batch.count) \(Fmt.plural(batch.count, "объявление", "объявления", "объявлений")) на проверке")
                        .font(.on(15, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                    Text("Много сразу от одного автора — можно решить все одним действием. Автор получит уведомление по каждому.")
                        .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 8) {
                Button { ask = AdminAsk.batchFix(batch.uid, batch.count) } label: {
                    Label("Все на исправление", systemImage: "pencil").font(.on(13.5, .bold)).labelStyle(TightLabel()).foregroundStyle(AdminDecisionTone.fix.fg)
                        .padding(.horizontal, 12).frame(height: 38).frame(maxWidth: .infinity).background(Capsule().fill(AdminDecisionTone.fix.bg))
                }
                Button { ask = AdminAsk.batchDecline(batch.uid, batch.count) } label: {
                    Label("Отклонить все", systemImage: "xmark").font(.on(13.5, .bold)).labelStyle(TightLabel()).foregroundStyle(AdminDecisionTone.reject.fg)
                        .padding(.horizontal, 12).frame(height: 38).frame(maxWidth: .infinity).background(Capsule().fill(AdminDecisionTone.reject.bg))
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
        .overlay(alignment: .leading) { UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22).fill(Color(red: 0.91, green: 0.64, blue: 0.09)).frame(width: 4) }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.08), radius: 17, y: 10)
    }
}
