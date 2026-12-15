import SwiftUI

// Фото объявления у модератора (admin-photos.js сайта, 1.79.0): нажал на фото → «Сделать главным», «Обрезать», «Удалить»;
// двойное нажатие — крупно. Сохраняет POST /api/admin/listings/:id/photos, автор получает уведомление.
struct AdminPhotoTools: View {
    let listing: AdminListingPage.Detail
    var reload: @MainActor () async -> Void
    @EnvironmentObject private var app: AppState
    @State private var picked: String?
    @State private var viewer: PhotoViewer.Start?
    @State private var cropping: CropItem?
    @State private var askDelete = false
    @State private var busy = false

    struct CropItem: Identifiable { let src: String; var id: String { src } }

    private var photos: [String] { listing.photos }
    /// Фото → цвет варианта: подпись, что цвету показано именно его фото.
    private var colorOf: [String: String] {
        var m: [String: String] = [:]
        for it in listing.variants?.items ?? [] { for p in it.photos ?? [] { m[p] = it.color } }
        return m
    }

    var body: some View {
        if photos.isEmpty {
            Text("Без фото").font(.on(15)).foregroundStyle(T.muted).frame(maxWidth: .infinity).padding(.vertical, 28)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Фото · \(photos.count)").font(.on(18, .heavy)).foregroundStyle(T.text)
                    Spacer()
                    Text("Нажмите на фото — действия").font(.on(13)).foregroundStyle(T.muted)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(Array(photos.enumerated()), id: \.element) { i, p in tile(i, p) }
                }
                if let sel = picked {
                    HStack(spacing: 8) {
                        tool("Сделать главным", "star", T.text, T.surface) { save([sel] + photos.filter { $0 != sel }, cropped: [:], done: "Главное фото изменено") }
                            .disabled(photos.first == sel || busy).opacity(photos.first == sel ? 0.45 : 1)
                        tool("Обрезать", "crop", T.text, T.surface) { cropping = CropItem(src: sel) }.disabled(busy)
                        tool("Удалить", "trash", T.danger, T.dangerSoft) { askDelete = true }.disabled(busy)
                    }
                }
                Text("Двойное нажатие — открыть крупно. Работает и в опубликованных объявлениях, автор получит уведомление.")
                    .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
            .fullScreenCover(item: $viewer) { PhotoViewer(start: $0) }
            .sheet(item: $cropping) { c in AdminCropSheet(src: c.src) { image in await crop(c.src, image) } }
            .alert("Удалить фото?", isPresented: $askDelete) {
                Button("Удалить", role: .destructive) { if let sel = picked { save(photos.filter { $0 != sel }, cropped: [:], done: "Фото удалено") } }
                Button("Отмена", role: .cancel) {}
            } message: { Text("Фото пропадёт из объявления. Автор получит уведомление.") }
        }
    }

    private func tile(_ i: Int, _ p: String) -> some View {
        let on = picked == p
        return ZStack(alignment: .bottomLeading) {
            Color.clear.aspectRatio(1, contentMode: .fit)
                .overlay(RemoteImage(url: API.shared.media(p)))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text([i == 0 ? "Главное" : "\(i + 1)", colorOf[p]].compactMap { $0 }.joined(separator: " · "))
                .font(.on(11.5, .bold)).foregroundStyle(.white).lineLimit(1)
                .padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(.black.opacity(0.55))).padding(6)
        }
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? T.accentFill : .clear, lineWidth: 3))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { viewer = PhotoViewer.Start(photos: photos, page: i) }
        .onTapGesture { picked = on ? nil : p; Haptic.select() }
        .accessibilityLabel("Фото \(i + 1)")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    /// Кнопка панели фото: значок над подписью — три в ряд помещаются на любом iPhone.
    private func tool(_ t: String, _ icon: String, _ fg: Color, _ bg: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                Text(t).font(.on(12.5, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(fg).frame(maxWidth: .infinity).frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(bg))
        }
        .buttonStyle(PressStyle())
    }

    private static func file(_ url: String) -> String { String(url.split(separator: "/").last ?? "") }

    private func save(_ list: [String], cropped: [String: String], done: String) {
        busy = true
        Task {
            defer { busy = false }
            let body: [String: JSONValue] = ["photos": .array(list.map { .string(Self.file($0)) }),
                                             "cropped": .object(cropped.mapValues { .string($0) })]
            do {
                _ = try await API.shared.post("/api/admin/listings/\(listing.id)/photos", body, as: JSONValue.self)
                Haptic.success(); app.show(done); picked = nil
                await reload()
            } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
        }
    }

    /// Обрезанное фото — новой загрузкой, на место прежнего; сервер принимает только обрезанное из этого объявления.
    private func crop(_ src: String, _ image: UIImage) async {
        do {
            let up = try await Uploader.uploadPhoto(image)
            let list = photos.map { $0 == src ? (up.url ?? up.file) : $0 }
            save(list, cropped: [Self.file(src): up.file], done: "Фото обрезано")
        } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
    }
}

/// Обрезка: рамка (двигать — за середину, менять — за углы), пропорции «Свободно / 4:3 / 1:1 / 3:4», поворот.
struct AdminCropSheet: View {
    let src: String
    var done: @MainActor (UIImage) async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var original: UIImage?
    @State private var pic: UIImage?                 // повёрнутое фото — считается при повороте, а не на каждом кадре
    @State private var turn = 0
    @State private var ratio: CGFloat = 0
    @State private var rect: CGRect = .zero          // в пикселях повёрнутого фото
    @State private var start: CGRect?
    @State private var saving = false

    private static let ratios: [(String, CGFloat)] = [("Свободно", 0), ("4:3", 4.0 / 3), ("1:1", 1), ("3:4", 3.0 / 4)]
    private static let minSide: CGFloat = 60

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Button("Отмена") { dismiss() }.font(.on(16, .semibold)).foregroundStyle(T.accent)
                Spacer()
                Text("Обрезать фото").font(.on(17, .bold)).foregroundStyle(T.text)
                Spacer()
                Button { turn = (turn + 1) % 4; pic = original.map { Self.rotate($0, turn) }; reset() } label: { Image(systemName: "rotate.right").font(.system(size: 18, weight: .semibold)) }
                    .buttonStyle(.plain).foregroundStyle(T.text).frame(width: 40, height: 40).background(Circle().fill(T.surface))
                    .accessibilityLabel("Повернуть")
            }
            GeometryReader { g in
                if let pic { stage(pic, g.size) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            HStack(spacing: 8) {
                ForEach(Self.ratios, id: \.0) { t, r in
                    Button { ratio = r; reset() } label: {
                        Text(t).font(.on(14, .semibold)).foregroundStyle(ratio == r ? T.onInk : T.text)
                            .padding(.horizontal, 14).frame(height: 36).background(Capsule().fill(ratio == r ? T.ink : T.surface))
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Уберите номер, QR-код или лишнее с края фото.").font(.on(13)).foregroundStyle(T.muted)
            Button { Task { await save() } } label: { if saving { ProgressView().tint(.white) } else { Text("Сохранить") } }
                .buttonStyle(TButton(kind: .accent)).disabled(pic == nil || saving)
        }
        .padding(20)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .task {
            guard original == nil, let url = API.shared.media(src) else { return }
            original = await ImageCache.shared.load(url, px: 2400)
            pic = original
            reset()
        }
    }

    /// Фото вписано в область; рамка — поверх, в экранных точках.
    private func stage(_ pic: UIImage, _ box: CGSize) -> some View {
        let k = min(box.width / pic.size.width, box.height / pic.size.height)
        let w = pic.size.width * k, h = pic.size.height * k
        let ox = (box.width - w) / 2, oy = (box.height - h) / 2
        let r = CGRect(x: ox + rect.minX * k, y: oy + rect.minY * k, width: rect.width * k, height: rect.height * k)
        return ZStack(alignment: .topLeading) {
            Image(uiImage: pic).resizable().frame(width: w, height: h).offset(x: ox, y: oy)
            // Затемнение вне рамки
            Path { p in p.addRect(CGRect(x: ox, y: oy, width: w, height: h)); p.addRect(r) }
                .fill(.black.opacity(0.5), style: FillStyle(eoFill: true)).allowsHitTesting(false)
            Rectangle().strokeBorder(.white, lineWidth: 2).frame(width: r.width, height: r.height).offset(x: r.minX, y: r.minY)
                .contentShape(Rectangle())
                .gesture(DragGesture().onChanged { v in move(v.translation, k) }.onEnded { _ in start = nil })
            ForEach(["nw", "ne", "sw", "se"], id: \.self) { c in
                let x = c.hasSuffix("w") ? r.minX : r.maxX, y = c.hasPrefix("n") ? r.minY : r.maxY
                Circle().fill(.white).frame(width: 22, height: 22).shadow(radius: 2)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
                    .offset(x: x - 22, y: y - 22)
                    .gesture(DragGesture().onChanged { v in resize(c, v.translation, k) }.onEnded { _ in start = nil })
            }
        }
        .frame(width: box.width, height: box.height)
    }

    private func reset() {
        guard let pic else { return }
        let W = pic.size.width, H = pic.size.height
        guard ratio > 0 else { rect = CGRect(x: 0, y: 0, width: W, height: H); return }
        let cw = min(W, H * ratio), ch = cw / ratio
        rect = CGRect(x: (W - cw) / 2, y: (H - ch) / 2, width: cw, height: ch)
    }

    private func move(_ t: CGSize, _ k: CGFloat) {
        guard let pic else { return }
        let s = start ?? rect; start = s
        rect.origin.x = min(max(s.minX + t.width / k, 0), pic.size.width - s.width)
        rect.origin.y = min(max(s.minY + t.height / k, 0), pic.size.height - s.height)
    }

    private func resize(_ corner: String, _ t: CGSize, _ k: CGFloat) {
        guard let pic else { return }
        let s = start ?? rect; start = s
        let west = corner.hasSuffix("w"), north = corner.hasPrefix("n")
        let dx = t.width / k, dy = t.height / k
        var w = max(Self.minSide, s.width + (west ? -dx : dx)), h = max(Self.minSide, s.height + (north ? -dy : dy))
        let fitRatio = { if ratio > 0 { if w / h > ratio { w = h * ratio } else { h = w / ratio } } }
        fitRatio()
        w = min(w, west ? s.maxX : pic.size.width - s.minX); h = min(h, north ? s.maxY : pic.size.height - s.minY)
        fitRatio()
        rect = CGRect(x: west ? s.maxX - w : s.minX, y: north ? s.maxY - h : s.minY, width: w, height: h)
    }

    private func save() async {
        guard let pic else { return }
        saving = true; defer { saving = false }
        let scale = min(1, 1600 / max(rect.width, rect.height))
        let size = CGSize(width: (rect.width * scale).rounded(), height: (rect.height * scale).rounded())
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let out = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(origin: .zero, size: size))
            pic.draw(in: CGRect(x: -rect.minX * scale, y: -rect.minY * scale, width: pic.size.width * scale, height: pic.size.height * scale))
        }
        await done(out)
        dismiss()
    }

    /// Фото, повёрнутое на r четвертей по часовой.
    private static func rotate(_ img: UIImage, _ r: Int) -> UIImage {
        guard r % 4 != 0 else { return img }
        let side = r % 2 == 1
        let size = side ? CGSize(width: img.size.height, height: img.size.width) : img.size
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = img.scale
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            let c = ctx.cgContext
            c.translateBy(x: size.width / 2, y: size.height / 2)
            c.rotate(by: CGFloat(r) * .pi / 2)
            img.draw(in: CGRect(x: -img.size.width / 2, y: -img.size.height / 2, width: img.size.width, height: img.size.height))
        }
    }
}
