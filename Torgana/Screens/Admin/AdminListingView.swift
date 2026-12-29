import SwiftUI
import AVKit

// Проверка объявления (16.12, вариант B «Вкладки»): статус и №, фото с правкой, «Автопроверка» списком
// (красное — похоже на запрещённое, жёлтое — замечания, зелёное — чисто), вкладки «Объявление / Продавец / История»;
// после правки продавца первая вкладка — «Изменения» (AdminChanges.swift).
// У объявления на проверке решение — панелью внизу (✕ / «Исправить» / «Опубликовать», цвета как в очереди).
// После решения — следующее объявление из очереди (или в очередь, если оно было последним).
struct AdminListingView: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @State private var d: AdminListingPage?
    @Environment(\.dynamicTypeSize) private var size
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var part = 0   // 0 — объявление, 1 — продавец, 2 — история, 3 — изменения (1.104.0)
    @State private var partSet = false

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: "Проверка объявления", icon: "tray.full.fill", tone: .blue)
                if let d {
                    content(d)
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 4, image: 64)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        #if DEBUG
        .task {   // снимок «/admin/l/…#bottom» — решение, продавец и жалобы
            guard UserDefaults.standard.bool(forKey: "bottom") else { return }
            try? await Task.sleep(for: .seconds(3))
            proxy.scrollTo("adm-decision", anchor: .top)
        }
        #endif
        }
        .sitePage()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let l = d?.listing, l.status == "pending" { AdminDecisionBar(id: l.id, risky: !l.matches.isEmpty, wait: l.needDoc?.waits == true, ask: $ask) { await decided() } }
        }
        .hidesTabBar()
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await decided() } }
    }

    private func load() async {
        do {
            let page: AdminListingPage = try await API.shared.get("/api/admin/listings/\(id)")
            if !partSet { part = page.edit == nil ? 0 : 3; partSet = true }   // изменённое — сразу на «Изменения»
            d = page; error = nil
        }
        catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить объявление") } }
    }

    /// Решение принято — следующее в очереди вместо этого экрана; очередь пуста — назад к ней.
    private func decided() async {
        var path = nav.paths[nav.tab] ?? []
        if !path.isEmpty { path.removeLast() }
        if let next = d?.next { path.append(.admin(.listing(next))) }
        else if !path.contains(where: { if case .admin(.listings) = $0 { true } else { false } }) { path.append(.admin(.listings(.pending))) }
        nav.paths[nav.tab] = path
    }

    @ViewBuilder private func content(_ d: AdminListingPage) -> some View {
        let l = d.listing
        let words = l.matches.flatMap(\.words)
        let open = d.reports.filter { $0.resolvedAt == nil }.count
        top(d)
        AdminPhotoTools(listing: l) { await load() }
        autoCheck(l)
        if let n = l.needDoc { AdminDocCard(rule: n.rule, doc: n.doc, listing: l.id, need: n, ask: $ask) { await load() } }
        else if l.category == "services" {
            AdminSmallButton(title: "Запросить документ на услугу", icon: "doc.badge.plus") { Task { ask = await AdminDocCard.request(l.id, nil) } }
        }
        parts(reports: d.reports.count, edit: d.edit?.count)
        switch part {
        case 3: if let e = d.edit { AdminChangesPanel(edit: e, seller: d.seller) }
        case 1: AdminSellerPanel(u: d.seller, ask: $ask) { await load() }
        case 2: AdminHistoryPanel(events: d.events)
        default:
            VStack(alignment: .leading, spacing: 12) {
                Text(AdminHighlight.text(l.title, stems: words)).font(.on(20, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                if let t = l.description, !t.isEmpty {
                    Text(AdminHighlight.text(t, stems: words)).font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                } else { Text("Описания нет").font(.on(15)).foregroundStyle(T.muted) }
                if let v = l.video, let url = API.shared.media(v) {
                    VStack(alignment: .leading, spacing: 6) {
                        AdminVideo(url: url)
                        Label("Видео — проверьте так же, как фото: только этот товар, без контактов и ссылок", systemImage: "video").font(.on(13)).foregroundStyle(T.muted)
                    }
                }
                specs(l)
            }
            .panel(radius: 22, padding: 16)
            if l.status == "rejected", let r = l.rejectReason, !r.isEmpty { banner(l.rejectFinal == true ? "Отклонено насовсем:" : "Что исправить:", r, T.danger, T.dangerSoft) }
            if l.appealAt != nil { banner("Апелляция автора:", l.appealText ?? "", T.warn, T.warnSoft) }
            if !d.reports.isEmpty { AdminReportsPanel(items: d.reports) }
            // Не на проверке (жалобы, апелляция, опубликованное) — решение здесь, на проверке — панелью внизу.
            if l.status != "pending" {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Решение").font(.on(18, .heavy)).foregroundStyle(T.text)
                    AdminActionsView(list: AdminDecision.actions(id: l.id, status: l.status, rejectFinal: l.rejectFinal, appealAt: l.appealAt, reports: open), ask: $ask) { await decided() }
                    Text("После решения откроется следующее объявление из очереди.").font(.on(13)).foregroundStyle(T.muted)
                }
                .panel(radius: 22, padding: 16)
                .id("adm-decision")
            }
        }
    }

    /// Вкладки «Объявление / Продавец / История» (у объявления с жалобами — число у «Объявления»);
    /// после правки продавца первой — «Изменения» с числом пунктов (16.12, вариант C).
    private func parts(reports: Int, edit: Int?) -> some View {
        let tabs: [(Int, String, Int?)] = (edit.map { [(3, "Изменения", $0)] } ?? []) + [(0, "Объявление" + (reports > 0 ? " · \(reports)" : ""), nil), (1, "Продавец", nil), (2, "История", nil)]
        return HStack(spacing: 0) {
            ForEach(tabs, id: \.0) { i, t, n in
                Button { part = i; Haptic.select() } label: {
                    HStack(spacing: 4) {
                        Text(t).font(.on(edit == nil ? 14 : 12.5, .bold)).foregroundStyle(part == i ? T.text : T.muted).lineLimit(1).minimumScaleFactor(0.8)
                        if let n {
                            Text("\(n)").font(.on(11, .bold)).foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Capsule().fill(T.accentFill))
                        }
                    }
                    .frame(maxWidth: .infinity).frame(height: 38)
                    .background(Capsule().fill(part == i ? T.card : .clear).shadow(color: .black.opacity(part == i ? 0.08 : 0), radius: 5, y: 2))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(part == i ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))
    }

    /// «Автопроверка» списком: запрещённое — красным с найденными словами, замечания — жёлтым, ничего — зелёным.
    private func autoCheck(_ l: AdminListingPage.Detail) -> some View {
        let text = "\(l.title) \(l.description ?? "")"
        let bad = l.matches.count, warn = l.checks.count
        let chip: (String, Color) = bad > 0 ? ("\(bad) \(Fmt.plural(bad, "нарушение", "нарушения", "нарушений"))", T.danger)
            : warn > 0 ? ("\(warn) \(Fmt.plural(warn, "замечание", "замечания", "замечаний"))", AdminRisk.warn.ink) : ("Чисто", AdminRisk.ok.ink)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Автопроверка").font(.on(16, .heavy)).foregroundStyle(T.text)
                Spacer()
                Text(chip.0).font(.on(12.5, .bold)).foregroundStyle(chip.1).padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(chip.1.opacity(0.12)))
            }
            .padding(.bottom, 6)
            ForEach(l.matches, id: \.self) { m in
                checkRow(.bad, "\(m.title): \(found(text, m.words).joined(separator: ", "))", ref: nil)
            }
            ForEach(l.checks, id: \.self) { c in checkRow(.warn, c.text, ref: c.ref) }
            if bad == 0 && warn == 0 { checkRow(.ok, "Ничего не нашла: запрещённых слов, контактов и повторов нет", ref: nil) }
            if bad > 0 {
                HStack(spacing: 4) {
                    Text("Слова подсвечены в тексте.").font(.on(12.5)).foregroundStyle(T.muted)
                    Button("Правила") { nav.push(.page("rules")) }.font(.on(12.5, .bold)).buttonStyle(QuietStyle()).underline()
                }
                .padding(.top, 8)
            }
        }
        .panel(radius: 22, padding: 16)
    }

    private func checkRow(_ r: AdminRisk, _ text: String, ref: Int?) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: r == .ok ? "checkmark" : "exclamationmark.triangle").font(.system(size: 12, weight: .bold)).foregroundStyle(r.ink)
                .frame(width: 26, height: 26).background(Circle().fill(r.color.opacity(0.14)))
            Text(text).font(.on(14)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            Spacer(minLength: 0)
            if let ref { Button("открыть") { nav.push(.admin(.listing(ref))) }.font(.on(13.5, .bold)).buttonStyle(QuietStyle()).padding(.top, 4) }
        }
        .padding(.vertical, 8)
        .overlay(alignment: .top) { T.line.frame(height: 1) }
    }

    private func top(_ d: AdminListingPage) -> some View {
        let l = d.listing
        let tone: Color = l.status == "active" ? T.accent : l.status == "rejected" ? T.danger : T.text2
        return HStack(spacing: 10) {
            Text(AdminStatus.label(l.status, final: l.rejectFinal)).font(.on(12.5, .bold)).foregroundStyle(tone).lineLimit(1).fixedSize()
                .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(tone.opacity(0.12)))
            if !size.isAccessibilitySize { Text("№ \(String(l.id))").font(.on(14)).foregroundStyle(T.muted) }   // с крупным шрифтом место — кнопке
            Spacer(minLength: 0)
            if l.status == "active" {
                Button("На сайте") { nav.push(.listing(l.id)) }.buttonStyle(TButton(kind: .line, height: 36, full: false))
            }
            Button(d.next != nil ? "Следующее" : "В очередь") {
                if let n = d.next { nav.push(.admin(.listing(n))) } else { nav.push(.admin(.listings(.pending))) }
            }
            .buttonStyle(TButton(kind: .soft, height: 36, full: false))
        }
    }

    /// Слова из текста, совпавшие с основами (как написаны у автора), без повторов; не нашлись — сами основы.
    private func found(_ text: String, _ stems: [String]) -> [String] {
        let marked = AdminHighlight.text(text, stems: stems)
        var out: [String] = []
        for run in marked.runs where run.backgroundColor != nil {
            let w = String(marked[run.range].characters)
            if !out.contains(w) { out.append(w) }
        }
        return out.isEmpty ? stems : out
    }

    /// Все поля — как specs сайта: раздел, характеристики, цена (у вариантов — «от» и общая), город, состояние, счётчики.
    private func specs(_ l: AdminListingPage.Detail) -> some View {
        var rows: [(String, String)] = [("Категория", AdminNames.category(l.category)), ("Раздел", AdminNames.sub(l.category, l.subcategory) ?? "—")]
        rows += (l.specs ?? []).compactMap { s in s.label.map { ($0, s.value ?? "—") } }
        if let v = l.variants {
            rows.append(("Цена", "\(VariantText.price(l.price, unit: l.priceUnit, from: v.priceFrom == true)) · общая \(Fmt.price(v.base, unit: l.priceUnit))"))
            rows.append(("Цвета и размеры", variantsText(v, unit: l.priceUnit)))
        } else { rows.append(("Цена", Fmt.price(l.price, unit: l.priceUnit))) }
        rows.append(("Город", l.city ?? "—"))
        if let m = l.metro, !m.isEmpty { rows.append(("Метро", m)) }
        if let x = l.district, !x.isEmpty { rows.append(("Район", x)) }
        rows += [("Состояние", AdminNames.condition(l.condition)), ("Доставка", l.delivery == true ? "Отправит по России" : "Только встреча"),
                 ("Создано", Fmt.dayTime(l.createdAt)), ("Изменено", Fmt.dayTime(l.updatedAt)), ("Просмотры", Fmt.number(l.views ?? 0)),
                 ("В избранном", Fmt.number(l.favCount ?? 0)), ("Диалогов", Fmt.number(l.chats ?? 0))]
        return VStack(spacing: 0) {
            ForEach(rows.indices, id: \.self) { i in
                if i > 0 { Divider().overlay(T.line) }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(rows[i].0).font(.on(14)).foregroundStyle(T.muted).frame(width: 120, alignment: .leading)
                    Text(rows[i].1).font(.on(14.5, .semibold)).foregroundStyle(T.text).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 10)
            }
        }
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.raised))
    }

    /// «Чёрный: S, M (нет), XL — 13 900 ₽ · Белый: M» — своя цена только если не общая (listingVariantsText сайта).
    private func variantsText(_ v: ListingVariants, unit: String?) -> String {
        let u = v.axis.unit.map { " \($0)" } ?? ""
        return v.items.map { it in
            let list = it.sizes.map { s in
                "\(s.title)\(u)\(s.price != nil && s.price != v.base ? " — \(Fmt.price(s.price, unit: unit))" : "")\(s.out == true ? " (нет)" : "")"
            }.joined(separator: ", ")
            return it.color.isEmpty ? list : "\(it.color): \(list)"
        }.joined(separator: " · ")
    }

    private func banner(_ k: String, _ v: String, _ fg: Color, _ bg: Color) -> some View {
        Text("\(Text(k).font(.on(14.5, .bold))) \(v)").font(.on(14.5)).foregroundStyle(fg).fixedSize(horizontal: false, vertical: true)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(bg))
    }
}

/// Видео объявления: плеер создаётся один раз, а не при каждой перерисовке.
private struct AdminVideo: View {
    let url: URL
    @State private var player: AVPlayer?
    var body: some View {
        VideoPlayer(player: player).frame(height: 220).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .onAppear { if player == nil { player = AVPlayer(url: url) } }
            .onDisappear { player?.pause() }
    }
}
