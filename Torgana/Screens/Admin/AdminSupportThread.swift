import SwiftUI

// Обращение в поддержку у модератора: чат, фото и файлы, удаление сообщений, «Кто пишет» (admin-support.js сайта).

/// Обращение: переписка, быстрые ответы, «Решено», «Кто пишет».
struct AdminSupportThread: View {
    let id: Int
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var app: AppState
    @State private var thread: JSONValue?
    @State private var user: JSONValue?
    @State private var messages: [JSONValue] = []
    @State private var gone: Set<Int> = []   // удалённые модератором: у пользователя их нет, здесь — с пометкой
    @State private var readUpTo = 0
    @State private var confirm: AdminConfirm?
    @State private var error: String?
    @State private var text = ""
    @State private var sending = false
    @State private var who = false
    @State private var ask: ReasonAsk?
    @State private var pending: PendingUpload?          // фото или файл, которые сейчас загружаются
    @State private var uploading: Task<Void, Never>?
    @State private var viewer: PhotoViewer.Start?

    @State private var work = false   // «Ещё разбираемся»: ответ за нами, вопрос сам не закроется

    private static let quick: [(String, (String) -> String)] = [
        ("Здравствуйте! Разбираемся", { n in "Здравствуйте\(n.isEmpty ? "" : ", \(n)")! Разбираемся, скоро ответим." }),
        ("Пришлите скриншот", { _ in "Пришлите, пожалуйста, скриншот — так разберёмся быстрее." }),
        ("Готово", { _ in "Готово! Если что-то ещё — пишите." })
    ]

    var body: some View {
        VStack(spacing: 0) {
            if let user {
                head(user)
                if let a = about { SupportAboutCard(about: a, action: { nav.open(path: thread?["about"]?["adminUrl"]?.string ?? "/admin") }).padding(.horizontal, 12).padding(.bottom, 6) }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 8) {   // не Lazy: высоты фото и файлов нужны сразу, иначе чат не докручивается до конца
                            ForEach(messages.indices, id: \.self) { i in bubble(messages[i]).id(i) }
                            Group {
                                if let pending { PendingBubble(upload: pending) { uploading?.cancel(); self.pending = nil } } else { readLine }
                            }
                            Color.clear.frame(height: 1).id("end")
                        }
                        .padding(16)
                    }
                    .defaultScrollAnchor(.bottom)   // высота меняется, когда прячется нижняя панель, — держаться конца переписки
                    .onAppear { proxy.scrollTo("end", anchor: .bottom) }
                    .onChange(of: messages.count) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                    .onChange(of: pending == nil) { _, done in if !done { withAnimation { proxy.scrollTo("end", anchor: .bottom) } } }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        if thread?["no"].n ?? 0 > 0 {
                            Button { Haptic.select(); work.toggle() } label: { Label("Ещё разбираемся", systemImage: "clock").labelStyle(TightLabel()) }
                                .font(.on(13.5, .semibold)).foregroundStyle(work ? .white : T.text).padding(.horizontal, 12).frame(height: 32)
                                .background { if work { Capsule().fill(T.accentFill) } else { Capsule().fill(T.sunken) } }.buttonStyle(.plain)
                                .accessibilityHint("Вопрос останется за нами и сам не закроется").accessibilityAddTraits(work ? .isSelected : [])
                        }
                        ForEach(Self.quick.indices, id: \.self) { i in
                            Button(Self.quick[i].0) { text = Self.quick[i].1(String((user["name"].s).split(separator: " ").first ?? "")); work = i == 0 && thread?["no"].n ?? 0 > 0 }
                                .font(.on(13.5, .semibold)).foregroundStyle(T.text).padding(.horizontal, 12).frame(height: 32)
                                .background(Capsule().fill(T.sunken)).buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12)
                }
                AdminComposer(text: $text, placeholder: "Ответ поддержки…", sending: sending, busy: pending != nil,
                              onPhotos: { items in upload { await Uploader.send(photos: items, pending: { pending = $0 }, deliver: deliver) } },
                              onFile: { url in upload { await Uploader.send(file: url, pending: { pending = $0 }, deliver: deliver) } }) { await send() }
            } else if let error {
                LoadFailed(error: error) { await load() }.padding(20)
                Spacer()
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(T.bg.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .hidesTabBar()
        .task {
            await load()
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { await load() } }
        }
        .sheet(isPresented: $who) { if let user { AdminWhoSheet(u: user, seen: seen, thread: id, ask: $ask) } }
        .adminConfirm($confirm)
        .fullScreenCover(item: $viewer) { PhotoViewer(start: $0) }
        .onDisappear { uploading?.cancel() }
        .sheet(item: $ask) { a in ReasonSheet(ask: a) { await load() } }
    }

    private func load() async {
        do {
            let after = messages.last?["id"].n ?? 0
            let r: JSONValue = try await API.shared.get("/api/admin/support/\(id)", query: after > 0 ? ["after": String(after)] : [:])
            thread = r["thread"]
            if r["user"].present { user = r["user"] }
            let fresh = r["messages"].arr.filter { m in !messages.contains { $0["id"].n == m["id"].n } }
            if !fresh.isEmpty { messages += fresh }
            let del = Set(r["gone"].arr.map(\.n))
            if del != gone { withAnimation { gone = del } }
            if r["readUpTo"].n != readUpTo { readUpTo = r["readUpTo"].n }
            error = nil
        } catch { if !error.isCancellation && user == nil { self.error = error.userMessage("Не получилось открыть обращение") } }
    }

    private func send() async {
        let body = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }
        sending = true; text = ""
        do { try await deliver(["body": .string(body)]) }
        catch { text = body; if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
        sending = false
    }

    private func deliver(_ body: [String: JSONValue]) async throws {
        _ = try await API.shared.post("/api/admin/support/\(id)/messages", body.merging(["work": .bool(work)]) { a, _ in a }, as: JSONValue.self)
        work = false
        await load()
    }

    /// Одна загрузка за раз; крестик на превью отменяет её.
    private func upload(_ op: @escaping @MainActor () async -> Void) {
        uploading?.cancel()
        uploading = Task { await op(); if !Task.isCancelled { pending = nil } }
    }

    private var seen: AdminSeen? { AdminSeen(thread?["seen"]) }
    /// К чему приложен вопрос: объявление, продавец, платёж.
    private var about: SupportAbout? {
        guard let a = thread?["about"], let title = a["title"]?.string else { return nil }
        return SupportAbout(ref: a["ref"].s, kind: a["kind"].s, title: title, sub: a["sub"]?.string, photo: a["photo"]?.string, url: nil)
    }

    /// Удалить у пользователя (у модераторов остаётся с пометкой) или вернуть.
    private func mark(_ mid: Int, remove: Bool) async {
        do {
            let r: JSONValue = try await API.shared.post("/api/admin/support/\(id)/messages/\(mid)/\(remove ? "remove" : "restore")", [String: String](), as: JSONValue.self)
            Haptic.success()
            withAnimation {
                if remove { gone.insert(mid) } else { gone.remove(mid) }
                if let i = messages.firstIndex(where: { $0["id"].n == mid }), let m = r["message"] { messages[i] = m }
            }
            await load()
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }

    /// Последнее слово за поддержкой: прочитал ли его человек.
    @ViewBuilder private var readLine: some View {
        if let reply = thread?["reply"], reply["at"].double != nil {
            let at = reply["readAt"].double
            HStack(spacing: 5) {
                Spacer(minLength: 0)
                Ticks(read: at != nil)
                Text(at.map { "Прочитано \(Fmt.dayTime($0))" } ?? "Ещё не прочитано").font(.on(12.5)).foregroundStyle(T.muted)
            }
        }
    }

    private func toggleDone() async {
        let closed = thread?["closed"].b == true
        do {
            _ = try await API.shared.post("/api/admin/support/\(id)/\(closed ? "reopen" : "close")", [String: String](), as: JSONValue.self)
            Haptic.success(); app.show(closed ? "Вопрос снова открыт" : "Вопрос закрыт")
            messages = []; await load()
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }

    private func head(_ u: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                BackButton()
                Button { who = true } label: {
                    HStack(spacing: 10) {
                        AdminAvatar(name: u["name"].s, url: u["avatar"]?.string, size: 38, seen: seen)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(u["name"].s).font(.on(15.5, .bold)).foregroundStyle(T.text).lineLimit(1)
                            Text(AdminSeen.text(seen)).foregroundStyle(seen?.online == true ? T.good : T.muted).font(.on(12.5)).lineLimit(1)
                        }
                        Image(systemName: "info.circle").foregroundStyle(T.muted)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Кто пишет")
                Spacer(minLength: 0)
                Button { Task { await toggleDone() } } label: {
                    if thread?["closed"].b == true { Text("Открыть снова") } else { Label("Решено", systemImage: "checkmark") }
                }
                .buttonStyle(TButton(kind: thread?["closed"].b == true ? .line : .accent, height: 36, full: false))
            }
            // Номер, состояние и тема — своей строкой: рядом с «Решено» им тесно.
            HStack(spacing: 8) {
                AdminSupportChip(x: thread)
                if thread?["no"].n ?? 0 > 0 { AdminSupportTopic(x: thread) }
                Text(AdminSupportText.tail(thread)).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
            }
            .padding(.leading, 4)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
    }

    @ViewBuilder private func bubble(_ m: JSONValue) -> some View {
        let staff = m["mine"].b, mid = m["id"].n, off = gone.contains(mid)
        HStack(alignment: .bottom, spacing: 2) {
            if staff { Spacer(minLength: 24); if !off { trash(mid) } }
            VStack(alignment: .leading, spacing: 4) {
                Group {
                    if let ph = m["photo"]?.string, !ph.isEmpty {
                        RemoteImage(url: API.shared.media(ph)).frame(width: 200, height: 150).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .contentShape(Rectangle()).onTapGesture { openPhoto(ph) }
                            .accessibilityLabel("Фото, открыть").accessibilityAddTraits(.isButton)
                    }
                    if let f = m["file"], let name = f["name"]?.string {   // удалённый файл по ссылке не открывается, пока сообщение не вернут
                        if off { Label(name, systemImage: "doc").font(.on(14, .semibold)).foregroundStyle(T.muted) }
                        else { FileBubble(file: ChatFile(url: f["url"].s, name: name, size: f["size"].n), mine: false) }
                    }
                    if let v = m["video"]?.string, let u = API.shared.media(v) { VideoBubble(url: u) }
                    if !m["body"].s.isEmpty { Text(m["body"].s).font(.on(15)).foregroundStyle(off ? T.muted : T.text).textSelection(.enabled) }
                }
                .opacity(off ? 0.8 : 1)
                if off {
                    Label(m["removed"]?["readAt"].double != nil ? "Удалено, но пользователь успел прочитать" : "Удалено, пользователь не видит", systemImage: "eye.slash")
                        .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                    Button("Вернуть") { Task { await mark(mid, remove: false) } }
                        .font(.on(13.5, .bold)).foregroundStyle(T.accent).buttonStyle(.plain).frame(minHeight: 32)
                }
                HStack(spacing: 4) {
                    Text(AdminTime.hm(m["createdAt"].double)).font(.on(11)).foregroundStyle(T.muted)
                    if staff && !off { Ticks(read: mid <= readUpTo) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(off ? .clear : staff ? T.msgOut : T.surface))
            .overlay { if off { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.faint, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])) } }
            if !staff { if !off { trash(mid) }; Spacer(minLength: 24) }
        }
    }

    /// Все фото обращения — листать на весь экран.
    private func openPhoto(_ path: String) {
        let photos = messages.compactMap { $0["photo"]?.string }
        viewer = PhotoViewer.Start(photos: photos, page: photos.firstIndex(of: path) ?? 0)
    }

    private func trash(_ mid: Int) -> some View {
        Button {
            confirm = AdminConfirm(title: "Удалить сообщение?", text: "У пользователя оно пропадёт из чата. У модераторов останется с пометкой, вернуть можно в любой момент.", button: "Удалить", destructive: true) {
                await mark(mid, remove: true)
            }
        } label: { Image(systemName: "trash").font(.system(size: 14, weight: .medium)).foregroundStyle(T.muted).frame(width: 36, height: 36).contentShape(Rectangle()) }
        .buttonStyle(.plain)
        .accessibilityLabel("Удалить сообщение")
    }
}
