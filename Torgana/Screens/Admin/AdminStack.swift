import SwiftUI

// «Разобрать» (решение владельца 31.12, вариант В; сайт — admin-stack.js): задачи стопкой, по одной. Решили — сразу следующая,
// «Потом» — в конец. У объявлений карточка показывает фото и описание, чтобы решать не вслепую.
struct AdminStackView: View {
    @EnvironmentObject private var nav: Nav
    @State private var left: [InboxTask]?
    @State private var total = 0
    @State private var done = 0
    @State private var error: String?
    @State private var ask: ReasonAsk?
    @State private var busy: UUID?
    @State private var page: AdminListingPage?
    @State private var viewer: PhotoViewer.Start?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                AdminHead(title: "Разобрать")
                if let left {
                    if let x = left.first {
                        bar
                        pile(x, left.count)
                        Button("Показать списком") { nav.replaceTop(.admin(.tasks(""))) }
                            .font(.on(15, .semibold)).foregroundStyle(T.accent).frame(maxWidth: .infinity, minHeight: 44).buttonStyle(.plain)
                    } else { finish }
                } else if let error {
                    LoadFailed(error: error) { await load() }
                } else {
                    SkeletonRows(count: 3, image: 64)
                }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .sitePage()
        .task { await load() }   // и после возврата из чата или поддержки: решённое там уходит из стопки
        .task(id: left?.first?.key) { await fill() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { next() } }
        .fullScreenCover(item: $viewer) { PhotoViewer(start: $0) }
    }

    // MARK: данные

    private func load() async {
        do {
            let fresh = try await InboxBuilder.load()
            if let old = left {
                let live = Dictionary(fresh.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
                let kept = old.compactMap { live[$0.key] }
                done += old.count - kept.count
                left = kept
            } else {
                left = fresh; total = fresh.count
                #if DEBUG
                let shot = UserDefaults.standard.string(forKey: "sheet") ?? ""   // снимки CI: «-sheet pending», «-sheet report», «-sheet sales»
                if let i = fresh.firstIndex(where: { "\($0.kind)" == shot }) { left = Array(fresh[i...] + fresh[..<i]) }
                #endif
            }
            error = nil
        } catch { if !error.isCancellation && left == nil { self.error = error.userMessage("Не получилось загрузить задачи") } }
    }

    /// Фото и описание объявления: их нет в списке задач, берём у страницы проверки.
    private func fill() async {
        page = nil
        guard let id = left?.first?.listing else { return }
        let p: AdminListingPage? = try? await API.shared.get("/api/admin/listings/\(id)")
        if !Task.isCancelled { page = p }
    }

    private func next() {
        guard left?.isEmpty == false else { return }
        done += 1
        withAnimation(.snappy(duration: 0.28)) { _ = left?.removeFirst() }
    }

    private func later() {
        guard let first = left?.first, (left?.count ?? 0) > 1 else { AppState.shared.show("Это последняя задача"); return }
        withAnimation(.snappy(duration: 0.28)) { left?.removeFirst(); left?.append(first) }
    }

    private func run(_ a: InboxAction) {
        if let r = a.ask { ask = r; return }
        if let p = a.path { nav.open(path: p); return }
        guard let url = a.post else { return }
        busy = a.id
        Task { await AdminAct.post(url, a.body, ok: a.ok) { next() }; busy = nil }
    }

    // MARK: вид

    private var bar: some View {
        Group {
            if total <= 14 {
                HStack(spacing: 5) {
                    ForEach(0..<max(total, 1), id: \.self) { i in Capsule().fill(i <= done ? T.accentFill.opacity(i < done ? 0.45 : 1) : Soft.bar) }
                }
            } else {
                GeometryReader { g in
                    Capsule().fill(Soft.bar).overlay(alignment: .leading) { Capsule().fill(T.accentFill).frame(width: max(6, g.size.width * Double(done) / Double(total))) }
                }
            }
        }
        .frame(height: 6)
        .accessibilityElement().accessibilityLabel("Разобрано \(done) из \(total)")
    }

    /// Под карточкой видны края следующих: сколько ещё в стопке.
    private func pile(_ x: InboxTask, _ n: Int) -> some View {
        card(x)
            .id(x.key)
            .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
            .background(alignment: .bottom) {
                if n > 1 { edge(Color.dyn(0xFFFFFF, 0x24262B)).padding(.horizontal, 15).offset(y: 10) }
            }
            .background(alignment: .bottom) {
                if n > 2 { edge(Color.dyn(0xE9ECF1, 0x202226)).padding(.horizontal, 30).offset(y: 20) }
            }
            .padding(.bottom, n > 2 ? 20 : n > 1 ? 10 : 0)
    }
    private func edge(_ c: Color) -> some View {
        UnevenRoundedRectangle(bottomLeadingRadius: 27, bottomTrailingRadius: 27, style: .continuous).fill(c).shadow(color: T.shDark.opacity(0.5), radius: 5, y: 3).frame(height: 60)
    }

    private func card(_ x: InboxTask) -> some View {
        let main = x.decisions, links = x.actions.filter { $0.kind == .link }
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                SoftIcon(icon: x.kind.icon, tone: x.kind.soft, size: 46)
                VStack(alignment: .leading, spacing: 1) {
                    Text(x.kind.title).font(.on(16, .bold)).foregroundStyle(T.text)
                    Text(x.at > 0 ? "ждёт \(adminAgo(x.at))" : "новая заявка").font(.on(13.5)).foregroundStyle(T.muted)
                }
                Spacer(minLength: 0)
                Text("\(min(done + 1, total)) из \(total)").font(.on(14, .semibold)).foregroundStyle(T.muted)
            }
            if x.listing != nil { photos }
            Text(x.title).font(.on(23, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            if let p = x.pending {
                Text("\(Text(p.price).font(.on(19, .heavy)).foregroundStyle(T.text))  \(p.meta)").font(.on(15)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                let (risk, why) = AdminRisk.of(flags: p.flags, checks: p.checks)
                note(risk == .ok ? "checkmark" : "exclamationmark.triangle", why, risk == .ok ? Soft.mint.ink : risk.ink, risk == .ok ? Soft.mint.fill : risk == .bad ? T.dangerSoft : T.warnSoft)
                if let e = p.edited, !e.isEmpty { say("Изменено: \(e)") }
            } else if !x.meta.isEmpty { Text(x.meta).font(.on(15)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
            if let f = x.flag, !f.isEmpty { note("exclamationmark.triangle", f, x.warn ? T.warn : T.danger, x.warn ? T.warnSoft : T.dangerSoft) }
            if let n = x.note, !n.isEmpty { say(n) }
            if let q = x.quote, !q.isEmpty { say(q) }
            if x.listing != nil, let page {
                ForEach(page.reports.filter { $0.resolvedAt == nil }) { r in say([r.reason, r.text].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")) }
                if let t = page.listing.description, !t.isEmpty { AdminStackText(text: t).id(page.listing.id) }
            }
            decisions(main)
            HStack(spacing: 0) {
                ForEach(links) { a in link(a.title == "Чат" ? "Открыть чат" : a.title, T.accent) { run(a) } }
                if links.isEmpty, let id = x.listing { link("Открыть", T.accent) { nav.push(.admin(.listing(id))) } }
                link("Потом", T.muted) { later() }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card).shadow(color: T.shDark, radius: 10, y: 6))
        .disabled(busy != nil)
    }

    @ViewBuilder private var photos: some View {
        let list = page?.listing.photos ?? []
        if page != nil && list.isEmpty {
            Label("Без фото", systemImage: "photo").font(.on(15, .semibold)).foregroundStyle(T.muted)
                .frame(maxWidth: .infinity, minHeight: 92).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if list.isEmpty { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface).frame(width: 168, height: 168) }
                    ForEach(list.indices, id: \.self) { i in
                        Button { viewer = .init(photos: list, page: i) } label: {
                            RemoteImage(url: API.shared.media(list[i])).frame(width: 168, height: 168).background(T.surface).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }
                        .buttonStyle(.plain).accessibilityLabel("Фото \(i + 1) из \(list.count)")
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.horizontal, -16)
        }
    }

    /// Одно решение — во всю ширину, два — рядом, три: спокойное сверху, под ним «На исправление» и «Отклонить».
    @ViewBuilder private func decisions(_ list: [InboxAction]) -> some View {
        VStack(spacing: 8) {
            if list.count > 2, let a = list.first {
                button(a)
                let rest = Array(list.dropFirst())
                ForEach(Array(stride(from: 0, to: rest.count, by: 2)), id: \.self) { i in
                    HStack(spacing: 8) { ForEach(rest[i..<min(i + 2, rest.count)]) { button($0) } }
                }
            } else { HStack(spacing: 8) { ForEach(list) { button($0) } } }
        }
        .padding(.top, 2)
    }

    @ViewBuilder private func button(_ a: InboxAction) -> some View {
        let label = Group { if busy == a.id { ProgressView() } else { Text(a.title).lineLimit(1).minimumScaleFactor(0.7) } }
        if a.kind == .accent, let p = left?.first?.pending {   // «Опубликовать» — зелёная; похоже на запрещённое — бледная, не зовёт нажать первой
            let risky = !(p.flags ?? "").trimmingCharacters(in: .whitespaces).isEmpty
            let tone = risky ? AdminDecisionTone.publishRisky : (fg: Color.white, bg: AdminDecisionTone.publish.bg)
            Button { run(a) } label: { label.font(.on(16, .semibold)).foregroundStyle(tone.fg).frame(maxWidth: .infinity).frame(height: 50).background(Capsule().fill(tone.bg)) }.buttonStyle(PressStyle())
        } else {
            let kind: TButton.Kind = switch a.kind { case .accent: .accent; case .warn: .warn; case .danger: .red; case .dangerLine: .danger; default: .soft }
            Button { run(a) } label: { label }.buttonStyle(TButton(kind: kind, height: 50))
        }
    }

    private func link(_ t: String, _ c: Color, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Text(t).font(.on(15, .semibold)).foregroundStyle(c).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
    }
    private func note(_ icon: String, _ text: String, _ ink: Color, _ fill: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: icon).font(.system(size: 14, weight: .bold))
            Text(text).font(.on(15, .semibold)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ink).padding(.horizontal, 14).padding(.vertical, 12).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill))
    }
    private func say(_ text: String) -> some View {
        Text(text).font(.on(15)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 15).padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
            .background(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous).fill(T.surface))
    }

    private var finish: some View {
        VStack(spacing: 8) {
            SoftIcon(icon: "checkmark", tone: .mint, size: 76).padding(.bottom, 8)
            Text(total > 0 ? "Всё разобрано" : "Разбирать нечего").font(.on(26, .heavy)).foregroundStyle(T.text)
            Text(total > 0 ? "\(Fmt.plural(done, "Решена", "Решены", "Решено")) \(done) \(Fmt.plural(done, "задача", "задачи", "задач"))" : "Новые задачи появятся сами").font(.on(16)).foregroundStyle(T.text2)
            Button("К модерации") { nav.replaceTop(.admin(.hub)) }.buttonStyle(TButton(kind: .accent, full: false)).padding(.top, 14)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 70)
    }
}

/// Описание объявления в стопке: длинное — свёрнуто.
private struct AdminStackText: View {
    let text: String
    @State private var open = false
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(text).font(.on(15)).foregroundStyle(T.text2).lineLimit(open || text.count < 220 ? nil : 4).fixedSize(horizontal: false, vertical: true)
            if text.count >= 220 { Button(open ? "Свернуть" : "Ещё") { withAnimation(.snappy) { open.toggle() } }.font(.on(15, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()) }
        }
    }
}
