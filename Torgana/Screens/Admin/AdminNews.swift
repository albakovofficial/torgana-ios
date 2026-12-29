import PhotosUI
import SwiftUI

// Модерация → Настройки → «Новости Торганы» (сайт: admin-news.js): написать, изменить, удалить новость. Люди видят её
// в колокольчике на капсуле «Торгана». Картинка — по желанию, на всю ширину. Без push и без числа на значке.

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

    var body: some View {
        AdminPanel(title: edit == nil ? "Новая новость" : "Изменить новость") {
            AdminField(label: "Заголовок", text: $title, placeholder: "Например: Разделы с объёмными картинками")
            AdminField(label: "Текст", text: $text, placeholder: "Коротко и просто: что изменилось и чем это удобно", lines: 4)
            if let url = API.shared.media(image.isEmpty || image.contains("/") ? image : "/uploads/\(image)") {
                NewsPicture(url: url).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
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
            Text("Картинка — по желанию: без неё новость покажется красивым текстом. Лучше широкая, примерно 9 : 5.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
        }
        .onChange(of: photo) { _, p in if let p { Task { await upload(p) } } }
        ForEach(items.indices, id: \.self) { i in row(items[i]) }
    }

    private func row(_ n: JSONValue) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let url = API.shared.media(n["image"].s) { NewsPicture(url: url) }
            VStack(alignment: .leading, spacing: 6) {
                Text(Fmt.day(n["at"].double ?? 0)).font(.on(12.5, .semibold)).foregroundStyle(T.muted)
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

    private func start(_ n: JSONValue) {
        let img = n["image"].s
        edit = n["id"].n; title = n["title"].s; text = n["body"].s
        image = img.hasPrefix("/uploads/") ? String(img.dropFirst("/uploads/".count)) : img
    }

    private func reset() { edit = nil; title = ""; text = ""; image = "" }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false; photo = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
            image = try await Uploader.upload(img)
        } catch { AppState.shared.fail(error, "Не получилось загрузить фото") }
    }

    private func save() async {
        let body: [String: JSONValue] = ["title": .string(title), "body": .string(text), "image": .string(image)]
        do {
            let _: JSONValue = try await API.shared.send(edit == nil ? "POST" : "PUT", edit.map { "/api/admin/news/\($0)" } ?? "/api/admin/news", body: body)
            Haptic.success()
            AppState.shared.show(edit == nil ? "Новость опубликована — она уже в колокольчике" : "Новость изменена")
            reset()
            await ctx.reload()
        } catch { AppState.shared.fail(error, "Не получилось сохранить") }
    }
}
