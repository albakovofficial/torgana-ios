import SwiftUI
import AVKit

// Проверка объявления «от и до» (/admin/l/:id сайта на телефоне, modParts в admin-content.js): статус и №,
// «Похоже на запрещённое» с найденными словами, автопроверка, название и описание с подсветкой, видео, фото с правкой,
// все поля, причина исправления и апелляция, решение, продавец, жалобы, история.
// После решения — следующее объявление из очереди (или в очередь, если оно было последним).
struct AdminListingView: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @State private var d: AdminListingPage?
    @State private var error: String?
    @State private var ask: ReasonAsk?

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
        .refreshable { await load() }
        .task { await load() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await decided() } }
    }

    private func load() async {
        do { d = try await API.shared.get("/api/admin/listings/\(id)"); error = nil }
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
        if !l.matches.isEmpty { matches(l) }
        if !l.checks.isEmpty { checks(l.checks) }
        Text(AdminHighlight.text(l.title, stems: words)).font(.on(24, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
        if let v = l.video, let url = API.shared.media(v) {
            VStack(alignment: .leading, spacing: 6) {
                AdminVideo(url: url)
                Label("Видео — проверьте так же, как фото: только этот товар, без контактов и ссылок", systemImage: "video").font(.on(13)).foregroundStyle(T.muted)
            }
        }
        AdminPhotoTools(listing: l) { await load() }
        section("Описание") {
            if let t = l.description, !t.isEmpty {
                Text(AdminHighlight.text(t, stems: words)).font(.on(15.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            } else { Text("Описания нет").font(.on(15)).foregroundStyle(T.muted) }
        }
        section("Все поля") { specs(l) }
        if l.status == "rejected", let r = l.rejectReason, !r.isEmpty { banner(l.rejectFinal == true ? "Отклонено насовсем:" : "Что исправить:", r, T.danger, T.dangerSoft) }
        if l.appealAt != nil { banner("Апелляция автора:", l.appealText ?? "", T.warn, T.warnSoft) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Решение").font(.on(18, .heavy)).foregroundStyle(T.text)
            AdminActionsView(list: AdminDecision.actions(id: l.id, status: l.status, rejectFinal: l.rejectFinal, appealAt: l.appealAt, reports: open), ask: $ask) { await decided() }
            Text("После решения откроется следующее объявление из очереди.").font(.on(13)).foregroundStyle(T.muted)
        }
        .panel(radius: 22, padding: 16)
        .id("adm-decision")
        AdminSellerPanel(u: d.seller, ask: $ask) { await load() }
        if !d.reports.isEmpty { AdminReportsPanel(items: d.reports) }
        AdminHistoryPanel(events: d.events)
    }

    private func top(_ d: AdminListingPage) -> some View {
        let l = d.listing
        let tone: Color = l.status == "active" ? T.accent : l.status == "rejected" ? T.danger : T.text2
        return HStack(spacing: 10) {
            Text(AdminStatus.label(l.status, final: l.rejectFinal)).font(.on(12.5, .bold)).foregroundStyle(tone)
                .padding(.horizontal, 10).frame(height: 26).background(Capsule().fill(tone.opacity(0.12)))
            Text("№ \(l.id)").font(.on(14)).foregroundStyle(T.muted)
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

    /// «Похоже на запрещённое»: раздел правил и найденные в тексте слова.
    private func matches(_ l: AdminListingPage.Detail) -> some View {
        let text = "\(l.title) \(l.description ?? "")"
        return VStack(alignment: .leading, spacing: 6) {
            Text("Похоже на запрещённое.").font(.on(15, .bold))
            ForEach(l.matches, id: \.self) { m in
                Text("\(m.title): \(found(text, m.words).joined(separator: ", "))").font(.on(14)).fixedSize(horizontal: false, vertical: true)
            }
            Text("Слова подсвечены в тексте ниже. Проверьте по правилам.").font(.on(13))
            Button("Правила площадки") { nav.push(.page("rules")) }.font(.on(13, .bold)).buttonStyle(.plain).underline()
        }
        .foregroundStyle(T.danger)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.dangerSoft))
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

    private func checks(_ list: [AdminCheck]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Обратите внимание — автопроверка:").font(.on(15, .bold))
            ForEach(list, id: \.self) { c in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: c.icon).font(.system(size: 14, weight: .semibold)).frame(width: 18).padding(.top, 2)
                    Text(c.text).font(.on(14)).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    if let r = c.ref { Button("открыть") { nav.push(.admin(.listing(r))) }.font(.on(14, .bold)).buttonStyle(.plain) }
                }
            }
        }
        .foregroundStyle(T.warn)
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.warnSoft))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.on(18, .heavy)).foregroundStyle(T.text)
            content()
        }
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
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.line, lineWidth: 1))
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
