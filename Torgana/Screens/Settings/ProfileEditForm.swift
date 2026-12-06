import SwiftUI
import PhotosUI

// MARK: - Профиль: фото, имя, телефон; почта и вход; удаление (правило Apple 5.1.1(v) — удалить можно в самом приложении)

struct ProfileEditForm: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var name = ""
    @State private var phone = ""
    @State private var photo: PhotosPickerItem?
    @State private var uploading = false
    @State private var saving = false
    @State private var askOff = false
    @State private var askErase = false
    @State private var verifyEmail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Фото по центру: камера на аватарке и две кнопки под ним.
            VStack(spacing: 14) {
                let me = (name: app.me?.name ?? "", avatar: app.me?.avatar, busy: uploading)   // подпись PhotosPicker — @Sendable
                PhotosPicker(selection: $photo, matching: .images) {
                    Avatar(name: me.name, url: me.avatar, size: 112)
                        .overlay { if me.busy { ProgressView().tint(.white).frame(width: 112, height: 112).background(Circle().fill(.black.opacity(0.35))) } }
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "camera.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.text)
                                .frame(width: 36, height: 36).background(Circle().fill(T.card)).shadow(color: Color(hex: 0x161A2B).opacity(0.18), radius: 6, y: 3)
                        }
                }
                .accessibilityLabel(app.me?.avatar == nil ? "Добавить фото" : "Сменить фото")
                HStack(spacing: 8) {
                    let pick = app.me?.avatar == nil ? "Добавить фото" : "Сменить фото"   // подпись PhotosPicker — @Sendable
                    PhotosPicker(selection: $photo, matching: .images) {
                        Label(pick, systemImage: "camera").font(.on(14.5, .semibold)).foregroundStyle(T.accent)
                            .padding(.horizontal, 15).frame(height: 38).background(Capsule().fill(T.accentSoft))
                    }
                    if app.me?.avatar != nil {
                        Button { Task { await removePhoto() } } label: {
                            Label("Убрать", systemImage: "trash").font(.on(14.5, .semibold)).foregroundStyle(T.text2)
                                .padding(.horizontal, 15).frame(height: 38).background(Capsule().fill(T.surface))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            group("Профиль") {
                VStack(spacing: 0) {
                    field("Имя") { TextField("Как к вам обращаться", text: $name).textContentType(.name) }
                    T.line.opacity(0.6).frame(height: 1).padding(.leading, 16)
                    field("Телефон") { TextField("+7 900 000-00-00", text: $phone).keyboardType(.phonePad).textContentType(.telephoneNumber) }
                }
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
                phoneNote.padding(.top, 8)
                Button { Task { await save() } } label: { if saving { ProgressView().tint(.white) } else { Text("Сохранить") } }
                    .buttonStyle(TButton(kind: .accent, height: 50))
                    .disabled(saving || !changed || name.trimmingCharacters(in: .whitespaces).count < 2)
                    .padding(.top, 14)
            }
            group("Вход") {
                SettingsGroup {
                    // Почта — только показать (без стрелки: менять её негде, нажимать нечего).
                    HStack(spacing: 12) {
                        Image(systemName: "envelope.fill").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                            .frame(width: 32, height: 32).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Tint.violet))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(app.me?.email ?? "Почта не указана").font(.on(15.5, .medium)).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.8)
                            Text(app.me?.emailVerified == true ? "Почта для входа · подтверждена" : "Почта для входа · не подтверждена").font(.on(12.5)).foregroundStyle(T.muted)
                        }
                        Spacer(minLength: 0)
                        // Не подтверждена — письмо с кодом (как verifyModal сайта).
                        if app.me?.emailVerified != true && app.config?.mail == true {
                            Button("Подтвердить") { Task { await startVerify() } }
                                .font(.on(14, .semibold)).foregroundStyle(T.accent)
                                .padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(T.accentSoft))
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14).frame(minHeight: 60)
                    .overlay(alignment: .bottom) { T.line.opacity(0.6).frame(height: 1).padding(.leading, 58) }
                    SettingsRow(icon: SettingsSection.password.icon, color: SettingsSection.password.tone.color, title: "Пароль и вход", sub: app.me.map(PasswordSettings.summary) ?? "", last: true) { nav.push(.settings(.password)) }
                }
            }
            if let f = app.me?.badges?.first { medal(f) }
            // Профиль владельца площадки удалить нельзя (как на сайте).
            if app.me?.isOwner != true {
                group("Удаление профиля") {
                    SettingsGroup {
                        SettingsRow(icon: "pause.fill", color: Tint.gray, title: "Удалить временно", sub: "Профиль и объявления скроются; вернуться — просто войти") { askOff = true }
                        SettingsRow(icon: "trash.fill", color: Tint.red, title: "Удалить навсегда", sub: "Объявления, фото, избранное — без восстановления", last: true) { askErase = true }
                    }
                }
            }
        }
        .sheet(item: Binding(get: { verifyEmail.map(VerifyTarget.init) }, set: { verifyEmail = $0?.email })) { t in
            CodeStep(email: t.email, back: { verifyEmail = nil }, done: {
                await app.refreshMe()
                verifyEmail = nil
                Haptics.play("success")
                app.show("Почта подтверждена")
            }, resendCode: { _ = try await API.shared.post("/api/me/verify") }, canChange: false)
            .presentationDragIndicator(.visible)
        }
        // Профиль может прийти с сервера позже, чем открылся экран, — заполнить поля, как только он есть.
        .onChange(of: app.me?.id, initial: true) { _, _ in
            guard let me = app.me, name.isEmpty else { return }
            name = me.name; phone = me.phone ?? ""
        }
        .onChange(of: photo) { _, item in if let item { Task { await upload(item) } } }
        .confirmationDialog("Удалить профиль временно?", isPresented: $askOff, titleVisibility: .visible) {
            Button("Удалить временно", role: .destructive) { Task { await app.dropAccount("/api/me/deactivate", done: "Профиль удалён временно. Чтобы вернуться — просто войдите") } }
        } message: { Text("Профиль и объявления скроются, вы выйдете на всех устройствах. Вернуться можно в любой момент: просто войдите.") }
        .eraseAlert($askErase)
    }

    /// Под телефоном: подтверждён через сервис — зелёная плашка; можно подтвердить — ссылка в «Пароль и вход».
    @ViewBuilder private var phoneNote: some View {
        if let via = app.me?.phoneVia, !via.isEmpty {
            note("checkmark.shield.fill", T.good, T.goodSoft, "Подтверждён через \(via == "vk" ? "VK ID" : "Яндекс ID") — у объявлений значок «Телефон подтверждён». Другим пользователям номер не показывается.")
        } else if !PasswordSettings.services(app).isEmpty {
            Button { nav.push(.settings(.password)) } label: {
                note("shield", T.accent, T.accentSoft, "Подтвердите номер через \(PasswordSettings.services(app).map(\.name).joined(separator: " или ")) — у объявлений появится значок «Телефон подтверждён». Другим пользователям номер не показывается.", more: "Подтвердить")
            }
            .buttonStyle(.plain)
        } else {
            Text("Телефон виден только вам и модераторам — покупателям его не показываем.").font(.on(12.5)).foregroundStyle(T.muted).padding(.horizontal, 8)
        }
    }

    private func note(_ icon: String, _ tint: Color, _ fill: Color, _ text: String, more: String? = nil) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 4) {
                Text(text).font(.on(13)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                if let more { Text(more).font(.on(13, .bold)).foregroundStyle(T.accent) }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(fill))
    }

    // Медаль «Один из первых»: номер и подпись — «Один из первых» или «Одна из первых».
    private func medal(_ f: FirstMedal) -> some View {
        group("Медаль") {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: "rosette").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(Circle().fill(Tone.yellow.gradient))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Медаль № \(f.no ?? 0)").font(.on(16, .bold)).foregroundStyle(T.text)
                        Text("Вы в первой тысяче продавцов Торганы — медаль видна в профиле и в ваших объявлениях.")
                            .font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text("Как её подписать").font(.on(13, .semibold)).foregroundStyle(T.text2)
                Seg(items: [("m", "Один из первых"), ("f", "Одна из первых")], value: Binding(get: { f.form ?? "m" }, set: { v in
                    guard v != f.form else { return }
                    Task {
                        do { try await patchMe(["medalForm": .string(v)]); app.show("Подпись медали: «\(v == "f" ? "Одна из первых" : "Один из первых")»") }
                        catch { app.fail(error) }
                    }
                }))
            }
            .panel(radius: 20, padding: 14)
        }
    }

    private struct VerifyTarget: Identifiable { let email: String; var id: String { email } }

    /// Письмо с кодом на почту профиля и окно ввода кода.
    private func startVerify() async {
        do {
            let r: JSONValue = try await API.shared.post("/api/me/verify")
            if r["already"] != nil { await app.refreshMe(); app.show("Почта уже подтверждена"); return }
            verifyEmail = r["email"]?.string ?? app.me?.email ?? ""
        } catch { app.fail(error) }
    }

    private var changed: Bool { name != (app.me?.name ?? "") || phone != (app.me?.phone ?? "") }

    private func group<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased()).font(.on(12, .bold)).tracking(0.8).foregroundStyle(T.faint).padding(.horizontal, 8).padding(.bottom, 8)
            content()
        }
        .padding(.top, 24)
    }

    private func field<C: View>(_ label: String, @ViewBuilder _ input: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.on(12.5, .semibold)).foregroundStyle(T.muted)
            input().font(.on(16.5)).foregroundStyle(T.text)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            try await patchMe(["name": .string(name.trimmingCharacters(in: .whitespaces)), "phone": .string(phone)])
            Haptics.play("success")
            app.show("Сохранено")
        } catch { app.fail(error, "Не получилось сохранить") }
    }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false; photo = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let img = UIImage(data: data) else { return }
            let file = try await Uploader.upload(img)
            try await patchMe(["avatar": .string(file)])
            app.show("Фото обновлено")
        } catch { app.fail(error, "Не получилось загрузить фото") }
    }

    private func removePhoto() async {
        do { try await patchMe(["avatar": .string("")]); app.show("Фото убрано") }
        catch { app.fail(error) }
    }

}
