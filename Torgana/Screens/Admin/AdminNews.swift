import PhotosUI
import SwiftUI

// Модерация → Настройки → «Новости Торганы» (сайт: admin-news.js): написать, изменить, удалить новость. Люди видят её
// в колокольчике на капсуле «Торгана». Картинка — по желанию, на всю ширину. Без push. Можно и окном при входе (GreetView.swift).

struct AdminNewsView: View {
    var body: some View {
        AdminPage(title: "Новости Торганы", icon: "sparkles", tone: .gray, load: { try await API.shared.get("/api/admin/news") }) { d, ctx in
            AdminNewsBody(items: d["items"].arr, ctx: ctx)
        }
    }
}

private struct AdminNewsBody: View {
    let items: [JSONValue]
    let ctx: AdminPageCtx
    @State private var edit: Int?          // номер новости, которую меняем; nil — новая
    @State private var title = ""
    @State private var text = ""
    @State private var image = ""          // файл из /api/uploads или картинка самого сайта
    @State private var photo: PhotosPickerItem?
    @State private var uploading = false
    @State private var popup = "0"         // окно при входе: сколько дней; keep — срок уже идёт, не меняем
    @State private var button = ""
    @State private var until: Double?       // до какого времени идёт окно у новости, которую меняем

    var body: some View {
        AdminPanel(title: edit == nil ? "Новая новость" : "Изменить новость") {
            AdminField(label: "Заголовок", text: $title, placeholder: "Например: Разделы с объёмными картинками")
            AdminField(label: "Текст", text: $text, placeholder: "Коротко и просто: что изменилось и чем это удобно", lines: 4)
            if let url = API.shared.media(image.isEmpty || image.contains("/") ? image : "/uploads/\(image)") {
                NewsPicture(url: url).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            AdminPick(label: "Окно при входе", options: (until.map { [("keep", "Как сейчас — до \(Fmt.day($0 - 1))")] } ?? []) + [("0", "Не показывать"), ("1", "1 день"), ("3", "3 дня"), ("7", "Неделя"), ("14", "2 недели")], value: $popup)
            if popup != "0" && popup != "keep" { AdminField(label: "Кнопка в окне", text: $button, placeholder: "Понятно") }
            HStack(spacing: 8) {
                let label = (busy: uploading, text: image.isEmpty ? "Картинка" : "Другая картинка")   // подпись PhotosPicker собирается вне главного потока
                PhotosPicker(selection: $photo, matching: .images) {
                    if label.busy { ProgressView().tint(T.text) } else { Label(label.text, systemImage: "photo") }
                }
                .buttonStyle(TButton(kind: .soft, height: 44)).disabled(uploading)
                if !image.isEmpty { Button("Убрать") { image = "" }.buttonStyle(TButton(kind: .soft, height: 44, full: false)) }
            }
            AdminSave(title: edit == nil ? "Опубликовать" : "Сохранить", kind: .accent) { await save() }
            if edit != nil { Button("Отмена") { reset() }.buttonStyle(TButton(kind: .line, height: 44)) }
            Text("Картинка — по желанию: без неё новость покажется красивым текстом. Лучше широкая, примерно 9 : 5. Окно открывается каждому один раз — на сайте и в приложении; в старых версиях приложения новость ждёт в колокольчике.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: photo) { _, p in if let p { Task { await upload(p) } } }
        ForEach(items.indices, id: \.self) { i in row(items[i]) }
    }

    private func row(_ n: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let url = API.shared.media(n["image"].s) { NewsPicture(url: url) }
            VStack(alignment: .leading, spacing: 6) {
                Text(Fmt.day(n["at"].double ?? 0) + (n["shown"].n > 0 ? " · увидели \(n["shown"].n)" : "")).font(.on(12.5, .semibold)).foregroundStyle(T.muted)
                if let u = live(n) { Text("Окно до \(Fmt.day(u - 1))").font(.on(12.5, .bold)).foregroundStyle(T.accent) }
                Text(n["title"].s).font(.on(17, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                if !n["body"].s.isEmpty { Text(n["body"].s).font(.on(14)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 8) {
                    Button("Изменить") { start(n) }.buttonStyle(TButton(kind: .soft, height: 40))
                    Button("Удалить") {
                        ctx.confirm.wrappedValue = AdminConfirm(title: "Удалить новость?", text: "«\(n["title"].s)» пропадёт из колокольчика у всех.", button: "Удалить", destructive: true) {
                            await ctx.act("DELETE", "/api/admin/news/\(n["id"].n)", ok: "Новость удалена")
                            if edit == n["id"].n { reset() }
                        }
                    }
                    .buttonStyle(TButton(kind: .danger, height: 40))
                }
                .padding(.top, 6)
            }
            .padding(16)
        }
        .background(T.card)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// Окно ещё показывается — до какого времени.
    private func live(_ n: JSONValue) -> Double? { n["popupUntil"].double.flatMap { $0 > Date().timeIntervalSince1970 * 1000 ? $0 : nil } }

    private func start(_ n: JSONValue) {
        let img = n["image"].s
        until = live(n); popup = until == nil ? "0" : "keep"; button = n["button"].s
        edit = n["id"].n; title = n["title"].s; text = n["body"].s
        image = img.hasPrefix("/uploads/") ? String(img.dropFirst("/uploads/".count)) : img
    }

    private func reset() { edit = nil; title = ""; text = ""; image = ""; popup = "0"; button = ""; until = nil }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false; photo = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
            image = try await Uploader.upload(img)
        } catch { AppState.shared.fail(error, "Не получилось загрузить фото") }
    }

    private func save() async {
        var body: [String: JSONValue] = ["title": .string(title), "body": .string(text), "image": .string(image)]
        if let days = Int(popup) { body["popupDays"] = .number(Double(days)); body["button"] = .string(button) }
        do {
            let _: JSONValue = try await API.shared.send(edit == nil ? "POST" : "PUT", edit.map { "/api/admin/news/\($0)" } ?? "/api/admin/news", body: body)
            Haptic.success()
            AppState.shared.show(edit == nil ? "Новость опубликована — она уже в колокольчике" : "Новость изменена")
            reset()
            await ctx.reload()
        } catch { AppState.shared.fail(error, "Не получилось сохранить") }
    }
}
