import SwiftUI
import PhotosUI

// Новая работа и правка (my-works.js сайта): фото, «До и после», видео, что сделали, срок, стоимость, заказ на Торгане.

@MainActor
final class WorkFormModel: ObservableObject {
    struct Photo: Identifiable { let id = UUID(); var image: UIImage?; var url: URL?; var file: String?; var failed = false }
    struct Clip { var poster: UIImage?; var file: String?; var progress = 0.0 }

    let id: Int?
    @Published var ready = false
    @Published var error: String?
    @Published var photos: [Photo] = []
    @Published var clip: Clip?
    @Published var ba = false
    @Published var title = ""
    @Published var text = ""
    @Published var days = ""
    @Published var price = ""
    @Published var done = ""
    @Published var kind: MyWorks.Kind?
    @Published var deal: Int?
    private(set) var kinds: [MyWorks.Kind] = []
    private(set) var deals: [MyWorks.Deal] = []
    private(set) var limits = MyWorks.Limits(works: 10, photos: 5, video: false, pins: 0)
    private(set) var work: Work?
    private var clipTask: Task<Void, Never>?

    init(id: Int?) { self.id = id }

    func load() async {
        guard !ready else { return }
        do {
            let my: MyWorks = try await API.shared.get("/api/me/works")
            kinds = my.kinds; limits = my.limits; deals = my.deals ?? []
            if let id {
                let e: WorkEdit = try await API.shared.get("/api/me/works/\(id)")
                let w = e.work
                work = w; deals = e.deals
                if let did = w.dealId, !deals.contains(where: { $0.id == did }) { deals.insert(.init(id: did, title: "Выбранный заказ", name: ""), at: 0) }
                let own = MyWorks.Kind(sub: w.sub ?? "", service: w.service ?? "", label: w.kind)
                if !kinds.contains(where: { $0.sub == own.sub && $0.service == own.service }) { kinds.insert(own, at: 0) }
                kind = kinds.first { $0.sub == own.sub && $0.service == own.service }
                photos = (w.files ?? []).map { Photo(url: API.shared.media($0.url), file: $0.file) }
                if let v = w.videoFile, !v.isEmpty { clip = Clip(file: v, progress: 1) }
                ba = w.ba; title = w.title; text = w.text ?? ""; days = w.days ?? ""; price = w.price.map { Fmt.number($0) } ?? ""
                done = w.done ?? ""; deal = w.dealId
            } else if kinds.count == 1 { kind = kinds[0] }
            ready = true; error = nil
        } catch { self.error = error.userMessage() }
    }

    func add(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard photos.count < limits.photos, let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { continue }
            let p = Photo(image: img)
            photos.append(p)
            await upload(p.id, img, camera: PhotoMeta.camera(data))
        }
    }
    func retry(_ p: Photo) { guard let img = p.image else { return }; Task { await upload(p.id, img, camera: nil) } }
    private func upload(_ pid: UUID, _ img: UIImage, camera: Bool?) async {
        if let i = photos.firstIndex(where: { $0.id == pid }) { photos[i].failed = false }
        do {
            let r = try await Uploader.uploadPhoto(img, camera: .some(camera))
            if let i = photos.firstIndex(where: { $0.id == pid }) { photos[i].file = r.file }
        } catch {
            if let i = photos.firstIndex(where: { $0.id == pid }) { photos[i].failed = true }
            AppState.shared.fail(error, "Фото не загрузилось")
        }
    }

    func add(video item: PhotosPickerItem) {
        clipTask?.cancel(); clip = Clip()
        clipTask = Task { [weak self] in
            guard let self else { return }
            do {
                guard let movie = try await item.loadTransferable(type: Movie.self) else { throw APIError(status: 0, message: "Не удалось открыть видео") }
                defer { try? FileManager.default.removeItem(at: movie.url) }
                _ = try await EditorModel.checkVideo(movie.url)
                self.clip?.poster = await VideoFrame.poster(movie.url)
                let file = try await Uploader.video(movie.url) { p in
                    Task { @MainActor [weak self] in if self?.clip?.file == nil { self?.clip?.progress = p } }
                }
                try Task.checkCancellation()
                self.clip?.file = file; self.clip?.progress = 1; Haptic.tap()
            } catch is CancellationError {} catch { self.clip = nil; AppState.shared.fail(error, "Видео не загрузилось") }
        }
    }
    func dropVideo() { clipTask?.cancel(); clip = nil }

    /// Что мешает отправить; nil — всё готово.
    var problem: String? {
        if photos.isEmpty { return "Добавьте хотя бы одно фото" }
        if photos.contains(where: { $0.file == nil }) || (clip != nil && clip?.file == nil) { return "Файлы ещё загружаются" }
        if kind == nil { return "Выберите вид услуги" }
        if title.trimmingCharacters(in: .whitespaces).count < 3 { return "Напишите, что это за работа" }
        return nil
    }
    func save() async throws {
        var body: [String: JSONValue] = [
            "title": .string(title), "text": .string(text), "days": .string(days), "price": .string(price), "done": .string(done), "ba": .bool(ba),
            "sub": .string(kind?.sub ?? ""), "service": .string(kind?.service ?? ""), "photos": .array(photos.compactMap(\.file).map { .string($0) }), "video": .string(clip?.file ?? "")
        ]
        if let deal { body["dealId"] = .number(Double(deal)) }
        let _: IdResult = try await API.shared.send(id == nil ? "POST" : "PATCH", "/api/me/works" + (id.map { "/\($0)" } ?? ""), body: body)
    }
}

struct WorkForm: View {
    @StateObject private var m: WorkFormModel
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var picked: [PhotosPickerItem] = []
    @State private var pickedVideo: PhotosPickerItem?
    @State private var phase = SendButton.Phase.idle
    @State private var sure = false

    init(id: Int?) { _m = StateObject(wrappedValue: WorkFormModel(id: id)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                PageCover(title: m.id == nil ? "Новая работа" : "Изменить работу", icon: "photo.on.rectangle", tone: .teal)
                if m.ready { form } else if let e = m.error { LoadFailed(error: e) { await m.load() } } else { LoadingView() }
            }
            .padding(.horizontal, 20)
            TabBarSpace()
        }
        .scrollDismissesKeyboard(.interactively)
        .sitePage()
        .task { await m.load() }
        .onChange(of: picked) { _, v in guard !v.isEmpty else { return }; picked = []; Task { await m.add(v) } }
        .onChange(of: pickedVideo) { _, v in guard let v else { return }; pickedVideo = nil; m.add(video: v) }
        .confirmationDialog("Удалить работу?", isPresented: $sure, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { Task { await drop() } }
        } message: { Text("Фото и описание сотрутся, вернуть их нельзя.") }
    }

    @ViewBuilder private var form: some View {
        if let w = m.work, w.status == "rejected" {
            Text("Нужно исправить. \(w.note ?? "")").font(.on(15, .semibold)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.dangerSoft))
        }
        media
        VStack(alignment: .leading, spacing: 16) {
            LabeledField(label: "Название") { TextField("Ванная 4 м² под ключ", text: limit($m.title, 60)).modifier(InputBox()) }
            if m.kinds.count > 1 {
                LabeledField(label: "Вид услуги") { FlowLayout(spacing: 8) { ForEach(m.kinds, id: \.self) { k in Chip(title: k.label, on: m.kind == k) { m.kind = k; Haptic.select() } } } }
            }
            LabeledField(label: "Что сделали") { TextField("Коротко: что было, что сделали, какие материалы", text: limit($m.text, 500), axis: .vertical).lineLimit(4...9).modifier(InputBox(multiline: true)) }
            HStack(alignment: .top, spacing: 10) {
                LabeledField(label: "Срок") { TextField("12 дней", text: limit($m.days, 20)).modifier(InputBox()) }
                LabeledField(label: "Стоимость, ₽") { TextField("85 000", text: $m.price).keyboardType(.numberPad).modifier(InputBox()) }
            }
            choice("Когда закончили", Work.month(m.done) ?? "Не указывать") {
                Button("Не указывать") { m.done = "" }
                ForEach(Work.months, id: \.self) { k in Button(Work.month(k) ?? k) { m.done = k } }
            }
            if !m.deals.isEmpty {
                choice("Заказ на Торгане", m.deals.first { $0.id == m.deal }.map(dealTitle) ?? "Нет, заказ был не здесь") {
                    Button("Нет, заказ был не здесь") { m.deal = nil }
                    ForEach(m.deals) { x in Button(dealTitle(x)) { m.deal = x.id } }
                }
                Text("Спросим клиента. Если он согласится, у работы будет отметка «Заказ на Торгане» и его отзыв.").font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, -6)
            }
        }
        .panel(radius: 26, padding: 18)
        Label("Только свои работы и фото. Люди на снимке должны быть согласны. Телефоны и ссылки модератор не пропустит.", systemImage: "checkmark.shield")
            .font(.on(15)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
            .padding(16).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.surface))
        SendButton(title: m.id == nil ? "Отправить на проверку" : "Сохранить", phase: phase) { Task { await send() } }
        if m.id != nil { Button { sure = true } label: { Label("Удалить работу", systemImage: "trash") }.buttonStyle(TButton(kind: .danger)) }
    }

    // MARK: фото и видео

    private var media: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Фото").font(.on(20, .heavy)).foregroundStyle(T.text)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(Array(m.photos.enumerated()), id: \.element.id) { i, p in tile(i, p) }
                if m.photos.count < m.limits.photos {
                    let n = m.photos.count, max = m.limits.photos
                    PhotosPicker(selection: $picked, maxSelectionCount: Swift.max(1, max - n), matching: .images) { Self.addLabel(n == 0 ? "Добавить" : "\(n) из \(max)") }.buttonStyle(.plain)
                }
            }
            Toggle(isOn: $m.ba.animation(.snappy)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Показать «До и после»").font(.on(16, .semibold)).foregroundStyle(T.text)
                    Text("Первые два фото станут ползунком").font(.on(14)).foregroundStyle(T.muted)
                }
            }
            .toggleStyle(SoftToggle(solid: true))
            if m.limits.video || m.clip != nil { video }
        }
        .panel(radius: 26, padding: 18)
    }
    private nonisolated static func addLabel(_ t: String) -> some View {
        VStack(spacing: 6) { Image(systemName: "camera").font(.system(size: 22, weight: .medium)); Text(t).font(.on(13.5, .semibold)).lineLimit(1).minimumScaleFactor(0.8) }
            .foregroundStyle(T.accent).frame(maxWidth: .infinity).aspectRatio(1, contentMode: .fit)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
    }
    private func tile(_ i: Int, _ p: WorkFormModel.Photo) -> some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay { if let img = p.image { Image(uiImage: img).resizable().scaledToFill() } else { RemoteImage(url: p.url) } }
            .overlay { if p.file == nil && !p.failed { ZStack { Color.black.opacity(0.3); ProgressView().tint(.white) } } else if p.failed { Button { m.retry(p) } label: { ZStack { Color.black.opacity(0.5); Image(systemName: "arrow.clockwise").font(.system(size: 20, weight: .bold)).foregroundStyle(.white) } }.buttonStyle(.plain).accessibilityLabel("Загрузить фото ещё раз") } }
            .overlay(alignment: .bottomLeading) { if m.ba && i < 2 { WorkTag(text: i == 0 ? "До" : "После").padding(6) } else if !m.ba && i == 0 { WorkTag(text: "Обложка").padding(6) } }
            .overlay(alignment: .topTrailing) { corner("xmark", "Убрать фото \(i + 1)") { m.photos.removeAll { $0.id == p.id } } }
            .overlay(alignment: .topLeading) { if i > 0 { corner("chevron.left", "Переместить левее") { m.photos.swapAt(i, i - 1) } } }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func corner(_ icon: String, _ label: String, _ go: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { go() }; Haptic.select() } label: {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: 0x15171C)).frame(width: 30, height: 30).background(Circle().fill(.white.opacity(0.94))).padding(5).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
    }
    @ViewBuilder private var video: some View {
        if let c = m.clip {
            HStack(spacing: 14) {
                ZStack { Color(hex: 0x14161C); if let img = c.poster { Image(uiImage: img).resizable().scaledToFill() }; Image(systemName: "play.fill").foregroundStyle(.white) }
                    .frame(width: 96, height: 72).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(c.file != nil ? "Видео добавлено" : "Загружаем, \(Int(c.progress * 100))%").font(.on(15.5, .semibold)).foregroundStyle(T.text).monospacedDigit()
                    Button("Убрать") { m.dropVideo() }.font(.on(15, .semibold)).foregroundStyle(T.danger).buttonStyle(.plain).frame(minHeight: 36)
                }
                Spacer(minLength: 0)
            }
        } else {
            PhotosPicker(selection: $pickedVideo, matching: .videos) {
                Label("Добавить видео до минуты", systemImage: "video").font(.on(16, .semibold)).foregroundStyle(T.text)
                    .frame(maxWidth: .infinity, minHeight: 52).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: мелочи

    private func dealTitle(_ x: MyWorks.Deal) -> String { x.name.isEmpty ? x.title : "\(x.title), \(x.name)" }
    private func choice<L: View>(_ label: String, _ value: String, @ViewBuilder _ menu: @escaping () -> L) -> some View {
        LabeledField(label: label) {
            Menu(content: menu) {
                HStack { Text(value).foregroundStyle(T.text).lineLimit(1); Spacer(); Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.muted) }
                    .modifier(InputBox()).contentShape(Rectangle())
            }
        }
    }
    private func limit(_ b: Binding<String>, _ n: Int) -> Binding<String> { Binding(get: { b.wrappedValue }, set: { b.wrappedValue = String($0.prefix(n)) }) }

    private func send() async {
        if let p = m.problem { app.show(p, bad: true); return }
        do {
            try await SendButton.run($phase) { try await m.save() }
            app.show("Работа у модератора. Обычно проверяем в тот же день")
            Task { await app.refreshMe() }
            dismiss()
        } catch { app.fail(error, "Не получилось отправить") }
    }
    private func drop() async {
        guard let id = m.id else { return }
        do {
            _ = try await API.shared.send("DELETE", "/api/me/works/\(id)", body: Optional<[String: String]>.none) as JSONValue
            app.show("Работа удалена"); Task { await app.refreshMe() }; dismiss()
        } catch { app.fail(error) }
    }
}
