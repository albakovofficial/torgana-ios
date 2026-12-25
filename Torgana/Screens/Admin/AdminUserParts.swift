import SwiftUI

// Части карточки пользователя в модерации: действия короткими плитками (вариант «Б» владельца 25.12, как userActions
// сайта), окно «Удалить профиль» с выбором, карточки бизнеса и галочки бренда, факты.

/// Что делать с пользователем — родитель решает (окна и запросы живут в AdminUserView).
enum AdminUserAction {
    case write, profile, removePhoto, fraud, block, delete, deactivate, restore, erase
}

struct AdminUserActions: View {
    let d: AdminUserData
    let run: (AdminUserAction) -> Void

    private var u: AdminUser { d.user }

    private struct Tile { let action: AdminUserAction; let icon: String; let tone: Tone; let title: String; var red = false }
    private var tiles: [Tile] {
        var t: [Tile] = []
        if u.avatar != nil { t.append(Tile(action: .removePhoto, icon: "photo.fill", tone: .teal, title: "Убрать фото")) }
        guard u.isAdmin != true, u.deletedAt == nil else { return t }
        t.append(Tile(action: .fraud, icon: "exclamationmark.triangle.fill", tone: .yellow, title: u.fraud == nil ? "Накрутка" : "Вернуть оценку"))
        t.append(u.blocked == true ? Tile(action: .block, icon: "checkmark", tone: .green, title: "Разблокировать")
                 : Tile(action: .block, icon: "lock.fill", tone: .red, title: "Заблокировать", red: true))
        if u.deactivatedAt != nil { t.append(Tile(action: .restore, icon: "arrow.clockwise", tone: .green, title: "Восстановить")) }
        t.append(Tile(action: .delete, icon: "trash.fill", tone: .gray, title: "Удалить"))
        return t
    }

    var body: some View {
        let list = tiles
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 9) {
                Text("Действия").font(.on(14, .bold)).foregroundStyle(T.muted).padding(.leading, 6).padding(.top, 4)
                // По две в ряд; последняя без пары — во всю ширину.
                ForEach(Array(stride(from: 0, to: list.count, by: 2)), id: \.self) { i in
                    HStack(spacing: 9) { ForEach(list[i..<min(i + 2, list.count)], id: \.title) { tile($0) } }
                }
            }
        }
    }

    private func tile(_ t: Tile) -> some View {
        Button { run(t.action) } label: {
            HStack(spacing: 9) {
                ToneTile(icon: t.icon, tone: t.tone, size: 34)
                Text(t.title).font(.on(14, .bold)).foregroundStyle(t.red ? T.sale : T.text).lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(minHeight: 62)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raisedSm))
        }
        .buttonStyle(PressStyle())
    }
}

/// «Удалить профиль»: временно (можно восстановить) или навсегда. off — уже удалён временно.
struct AdminDeleteSheet: View {
    let name: String
    let off: Bool
    let pick: (AdminUserAction) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Удалить профиль \(name)?").font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true).padding(.bottom, 6)
            if !off { row(.deactivate, "clock.fill", .gray, "Временно", "Профиль скроется, его можно восстановить") }
            row(.erase, "trash.fill", .red, "Навсегда", "Личные данные и объявления сотрутся", red: true)
            Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft)).padding(.top, 6)
            Spacer(minLength: 0)
        }
        .padding(20).padding(.top, 8)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.height(off ? 270 : 350)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func row(_ a: AdminUserAction, _ icon: String, _ tone: Tone, _ title: String, _ sub: String, red: Bool = false) -> some View {
        Button { pick(a) } label: {
            HStack(spacing: 12) {
                ToneTile(icon: icon, tone: tone, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.on(15, .bold)).foregroundStyle(red ? T.sale : T.text)
                    Text(sub).font(.on(13)).foregroundStyle(T.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint)
            }
            .padding(12).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.raisedSm))
        }
        .buttonStyle(PressStyle())
    }
}

/// Лёгкое нажатие: плитка чуть уменьшается.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.985 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Факты по два в ряд (adm-facts сайта); последний без пары — во всю ширину.
struct AdminFacts: View {
    let items: [(String, String)]
    var body: some View {
        let rows = stride(from: 0, to: items.count, by: 2).map { Array(items[$0..<min($0 + 2, items.count)]) }
        VStack(spacing: 2) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: 2) { ForEach(rows[r], id: \.0) { k, v in cell(k, v) } }.fixedSize(horizontal: false, vertical: true)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func cell(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(k).font(.on(12.5)).foregroundStyle(T.muted)
            Text(v).font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(3).minimumScaleFactor(0.75)
        }
        .padding(14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(T.surface)
    }
}

/// Карточка проверки (бизнес, галочка, тариф): заголовок, состояние плашкой, содержимое.
struct AdminTrustCard<Content: View>: View {
    let title: String
    let state: String
    var tone: Color = T.warn
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                Text(title).font(.on(15.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(state).font(.on(11.5, .bold)).foregroundStyle(tone).padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(tone.opacity(0.12)))
            }
            content()
        }
        .modifier(AdminCard())
    }
}

/// Небольшая кнопка карточки проверки.
struct AdminSmallButton: View {
    let title: String
    var icon: String? = nil
    var kind: TButton.Kind = .soft
    var disabled = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            if let icon { Label(title, systemImage: icon) } else { Text(title) }
        }
        .buttonStyle(TButton(kind: kind, height: 40, full: false)).disabled(disabled)
    }
}

/// «Удалить навсегда» — нужно написать слово УДАЛИТЬ (eraseModal сайта).
struct AdminEraseSheet: View {
    let name: String
    let send: (String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var word = ""
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Удалить профиль \(name) навсегда?").font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            Text("Личные данные сотрутся, объявления с фото, избранное и подписки удалятся. Платежи останутся обезличенными для учёта и возвратов. Отменить нельзя.")
                .font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            TextField("Напишите УДАЛИТЬ", text: $word).textInputAutocapitalization(.characters).autocorrectionDisabled().modifier(InputBox())
            Button {
                guard word.trimmingCharacters(in: .whitespaces).uppercased() == "УДАЛИТЬ" else { app.show("Чтобы удалить, напишите слово УДАЛИТЬ", bad: true); return }
                busy = true
                Task {
                    do { try await send("УДАЛИТЬ"); dismiss() } catch { if !error.isCancellation { app.show(error.userMessage(), bad: true) } }
                    busy = false
                }
            } label: { if busy { ProgressView().tint(.white) } else { Text("Удалить навсегда") } }
            .buttonStyle(TButton(kind: .red)).disabled(busy)
            Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft))
        }
        .padding(20)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}
