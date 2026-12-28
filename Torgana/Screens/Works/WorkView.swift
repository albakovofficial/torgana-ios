import SwiftUI

// Работа крупно (/w/N сайта): ползунок «До и после», фото и видео, срок и стоимость, отзыв клиента, «Хочу так же».

/// Ползунок «До и после»: слева — до, справа — после. Вертикальную прокрутку страницы не мешает.
struct BeforeAfter: View {
    let before: String
    let after: String
    @State private var x: CGFloat = 0.5

    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            ZStack(alignment: .leading) {
                RemoteImage(url: API.shared.media(after), maxPixel: 1600).frame(width: w, height: g.size.height).clipped()
                RemoteImage(url: API.shared.media(before), maxPixel: 1600).frame(width: w, height: g.size.height).clipped()
                    .mask(alignment: .leading) { Rectangle().frame(width: max(0, w * x)) }
                Rectangle().fill(.white).frame(width: 3).offset(x: w * x - 1.5)
                HStack(spacing: 5) { Image(systemName: "chevron.left"); Image(systemName: "chevron.right") }
                    .font(.system(size: 12, weight: .heavy)).foregroundStyle(Color(hex: 0x15171C))
                    .frame(width: 48, height: 48).background(Circle().fill(.white).shadow(color: .black.opacity(0.28), radius: 5, y: 2))
                    .offset(x: min(max(w * x - 24, 4), w - 52))
            }
            .overlay(alignment: .bottomLeading) { WorkTag(text: "До").padding(14) }
            .overlay(alignment: .bottomTrailing) { WorkTag(text: "После").padding(14) }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 8).onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) || x != 0.5 else { return }
                x = min(max(v.location.x / max(w, 1), 0.02), 0.98)
            })
        }
        .accessibilityElement()
        .accessibilityLabel("До и после")
        .accessibilityValue("Видно «до» на \(Int(x * 100)) процентов")
        .accessibilityAdjustableAction { d in x = min(max(x + (d == .increment ? 0.2 : -0.2), 0.02), 0.98) }
    }
}

/// Главный снимок с миниатюрами; он же — у модератора.
struct WorkMedia: View {
    enum Frame: Hashable { case pair(String, String), video(String), photo(String) }
    let title: String
    let photos: [String]
    let ba: Bool
    let video: String?
    var radius: CGFloat = 26
    /// Снимок заходит под часы: сверху углы прямые.
    var bleed = false
    var aspect: CGFloat = 1
    @State private var cur = 0
    @State private var page = 0
    @State private var gallery = false
    @State private var playing = false

    private var frames: [Frame] {
        var out: [Frame] = []
        let pair = ba && photos.count > 1
        if pair { out.append(.pair(photos[0], photos[1])) }
        if let video, !video.isEmpty { out.append(.video(video)) }
        for (i, p) in photos.enumerated() where !pair || i > 1 { out.append(.photo(p)) }
        if pair { out.append(.photo(photos[0])); out.append(.photo(photos[1])) }
        return out
    }
    /// Фото в том порядке, в каком их листает просмотр.
    private var order: [String] { frames.compactMap { if case .photo(let p) = $0 { p } else { nil } } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear.aspectRatio(aspect, contentMode: .fit)
                .overlay { if let f = frames[safe: cur] ?? frames.first { stage(f) } }
                .background(T.surface)
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: bleed ? 0 : radius, bottomLeadingRadius: radius, bottomTrailingRadius: radius, topTrailingRadius: bleed ? 0 : radius, style: .continuous))
            if frames.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(Array(frames.enumerated()), id: \.offset) { i, f in thumb(i, f) } }
                        .padding(.horizontal, bleed ? 20 : 2).padding(.vertical, 2)
                }
            }
        }
        .fullScreenCover(isPresented: $gallery) { Gallery(photos: order, page: $page) }
        .fullScreenCover(isPresented: $playing) { if let u = API.shared.media(video) { VideoScreen(url: u) } }
    }

    @ViewBuilder private func stage(_ f: Frame) -> some View {
        switch f {
        case .pair(let a, let b): BeforeAfter(before: a, after: b)
        case .video: Button { playing = true } label: { ZStack { Color(hex: 0x14161C); play(56) } }.buttonStyle(.plain).accessibilityLabel("Смотреть видео")
        case .photo(let p):
            Color.clear.overlay { RemoteImage(url: API.shared.media(p), maxPixel: 1600) }.clipped().contentShape(Rectangle())
                .onTapGesture { page = order.firstIndex(of: p) ?? 0; gallery = true }
                .accessibilityElement().accessibilityLabel("\(title), фото").accessibilityAddTraits(.isButton)
        }
    }
    private func play(_ size: CGFloat) -> some View {
        Image(systemName: "play.fill").font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(Circle().fill(.white.opacity(0.2)))
    }
    private func thumb(_ i: Int, _ f: Frame) -> some View {
        Button { withAnimation(.easeOut(duration: 0.18)) { cur = i }; Haptic.select() } label: {
            Group {
                switch f {
                case .pair(let a, let b):
                    HStack(spacing: 0) {
                        Color.clear.overlay(alignment: .leading) { RemoteImage(url: API.shared.media(a)).frame(width: 66, height: 66) }.clipped()
                        Color.clear.overlay(alignment: .trailing) { RemoteImage(url: API.shared.media(b)).frame(width: 66, height: 66) }.clipped()
                    }
                    .overlay { Rectangle().fill(.white).frame(width: 2) }
                case .video: ZStack { Color(hex: 0x1B1E27); play(30) }
                case .photo(let p): RemoteImage(url: API.shared.media(p))
                }
            }
            .frame(width: 66, height: 66).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(4)
            .overlay { if i == cur { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.accent, lineWidth: 3) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel({ if case .pair = f { "До и после" } else if case .video = f { "Видео" } else { "Фото \(i + 1)" } }())
        .accessibilityAddTraits(i == cur ? .isSelected : [])
    }
}

/// Срок, стоимость, когда закончили.
struct WorkFacts: View {
    let days: String?
    let price: Int?
    let month: String?
    var body: some View {
        let list: [(String, String)] = [("Срок", days ?? ""), ("Стоимость", price.map { Fmt.price($0) } ?? ""), ("Когда", month ?? "")].filter { !$0.1.isEmpty }
        if !list.isEmpty {
            HStack(alignment: .top, spacing: 8) {
                ForEach(list, id: \.0) { a, b in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a).font(.on(13)).foregroundStyle(T.muted)
                        Text(b).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(2).minimumScaleFactor(0.75)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12).padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.surface))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct WorkView: View {
    let id: Int
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var d: WorkPage?
    @State private var error: String?
    @State private var scrolled = false
    @State private var report = false
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let d { content(d) } else {
                    PageHeader().padding(.horizontal, 20)
                    if let error { LoadFailed(title: "Не открылось", error: error) { await load() }.padding(.horizontal, 20) } else { LoadingView() }
                }
            }
            if d?.canAsk == true { Color.clear.frame(height: 70) }
            TabBarSpace()
        }
        .ignoresSafeArea(.container, edges: d == nil ? [] : .top)
        .sitePage(glass: scrolled || d == nil)
        .overlay(alignment: .bottom) {
            if d?.canAsk == true {
                Button { same() } label: { Label("Хочу так же", systemImage: "bubble.left.fill") }
                    .buttonStyle(TButton(kind: .accent, height: 56)).disabled(busy)
                    .padding(.horizontal, 14).padding(.bottom, 92)
            }
        }
        .sheet(isPresented: $report) {
            ReasonSheet(ask: ReasonAsk(title: "Пожаловаться на работу", hint: "Модератор проверит. Мастер не узнает, кто пожаловался.", url: "/api/works/\(id)/report", ok: "Отправить",
                                       reasons: ["Это не его работа", "Это мои фото", "Телефон или ссылка на фото", "Оскорбительное или запрещённое"], placeholder: "Что не так", danger: false, done: "Спасибо, проверим")) {}
        }
        .task { await load() }
        .refreshable { await load() }
    }

    @ViewBuilder private func content(_ d: WorkPage) -> some View {
        let w = d.work
        WorkMedia(title: w.title, photos: w.photos, ba: w.ba, video: w.video, bleed: true)
            .overlay(alignment: .top) {
                HStack {
                    BackButton()
                    Spacer()
                    ShareLink(item: API.shared.url("/w/\(w.id)"), subject: Text(w.title)) { AirCircle(icon: "square.and.arrow.up") }.accessibilityLabel("Поделиться")
                }
                .padding(.horizontal, 20).padding(.top, 60)
            }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .global).maxY < 180 } action: { scrolled = $0 }
        VStack(alignment: .leading, spacing: 12) {
            if w.own == true, let s = w.status, s != "active" {
                Text(s == "rejected" ? "Исправьте работу. \(w.note ?? "")" : "На проверке. Клиенты увидят работу, когда её одобрит модератор.")
                    .font(.on(15, .medium)).foregroundStyle(s == "rejected" ? T.danger : T.text2).fixedSize(horizontal: false, vertical: true)
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(s == "rejected" ? T.dangerSoft : T.surface))
            }
            if w.askMe == true { ask }
            VStack(alignment: .leading, spacing: 8) {
                Text(w.title).font(.on(23, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Text(w.kind).font(.on(15, .medium)).foregroundStyle(T.muted)
                if let t = w.text, !t.isEmpty { Text(t).font(.on(16.5)).foregroundStyle(T.text2).lineSpacing(4).fixedSize(horizontal: false, vertical: true).padding(.top, 4) }
                WorkFacts(days: w.days, price: w.price, month: w.month).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .panel(radius: 26, padding: 18)
            if let r = w.review { deal(r) }
            master(d.seller)
            if w.own == true {
                Button { nav.push(.workForm(w.id)) } label: { Label("Изменить работу", systemImage: "pencil") }.buttonStyle(TButton(kind: .soft))
            } else {
                Button { if app.me == nil { app.requireLogin() } else { report = true } } label: { Label("Пожаловаться на работу", systemImage: "flag") }
                    .font(.on(14, .semibold)).foregroundStyle(T.muted).buttonStyle(.plain).frame(maxWidth: .infinity, minHeight: 44)
            }
        }
        .padding(.horizontal, 20)
    }

    /// Клиенту из сделки: можно ли показать, что это его заказ.
    private var ask: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Это ваш заказ?").font(.on(20, .heavy)).foregroundStyle(T.text)
            Text("Мастер хочет показать, что эту работу заказали на Торгане. Рядом будет ваше имя и отзыв, если вы его оставляли.")
                .font(.on(15.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Разрешить") { answer(true) }.buttonStyle(TButton(kind: .dark, height: 48))
                Button { answer(false) } label: { Text("Не показывать").minimumScaleFactor(0.8) }.buttonStyle(TButton(kind: .soft, height: 48))
            }
            .disabled(busy)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(radius: 26, padding: 18)
    }
    private func deal(_ r: Work.Review) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "checkmark").font(.system(size: 17, weight: .heavy)).foregroundStyle(T.good).frame(width: 44, height: 44).background(Circle().fill(T.goodSoft))
            VStack(alignment: .leading, spacing: 3) {
                Text("Заказ на Торгане").font(.on(19, .heavy)).foregroundStyle(T.text)
                Text("Сделку подтвердили обе стороны").font(.on(14.5)).foregroundStyle(T.muted)
                if let t = r.text, !t.isEmpty { Text("«\(t)»").font(.on(16)).foregroundStyle(T.text2).padding(.top, 4) }
                Text(r.stars.map { "\(r.name), \($0) из 5" } ?? "Клиент: \(r.name)").font(.on(14.5)).foregroundStyle(T.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .panel(radius: 26, padding: 18)
    }
    private func master(_ s: WorkPage.Master) -> some View {
        Button { nav.push(.user(s.id)) } label: {
            HStack(spacing: 12) {
                Avatar(name: s.name, url: s.avatar, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.name).font(.on(17, .bold)).foregroundStyle(T.text)
                    Text([s.status?.title, "\(s.total) \(Fmt.plural(s.total, "работа", "работы", "работ"))"].compactMap { $0 }.joined(separator: ", ")).font(.on(14.5)).foregroundStyle(T.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(T.muted)
            }
            .panel(radius: 26, padding: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        do { d = try await API.shared.get("/api/works/\(id)"); error = nil } catch { if d == nil { self.error = error.userMessage() } }
    }
    private func answer(_ ok: Bool) {
        busy = true
        Task {
            do {
                _ = try await API.shared.post("/api/works/\(id)/deal", ["ok": ok], as: JSONValue.self)
                app.show(ok ? "Спасибо! Отметка уже видна" : "Хорошо, отметку не покажем"); await load()
            } catch { app.fail(error) }
            busy = false
        }
    }
    /// «Хочу так же»: чат по объявлению мастера; работа уйдёт с первым сообщением.
    private func same() {
        guard app.me != nil else { app.requireLogin(); return }
        guard let w = d?.work else { return }
        busy = true
        Task {
            do {
                let r: IdResult = try await API.shared.post("/api/works/\(w.id)/chat", [String: String]())
                ChatDrafts.update(.conv(r.id)) { d in
                    d.work = ChatWork(id: w.id, title: w.title)
                    if d.text.isEmpty { d.text = "Здравствуйте! Хочу так же. Сколько это будет стоить и когда можете начать?" }
                }
                nav.push(.chat(r.id))
            } catch { app.fail(error) }
            busy = false
        }
    }
}
