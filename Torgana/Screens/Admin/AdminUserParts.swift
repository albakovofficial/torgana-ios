import SwiftUI

// Части карточки пользователя в модерации: действия плитками (вариант «А» владельца 15.12, как userActions сайта),
// зона удаления в красном пунктире, карточки бизнеса и галочки бренда, факты.

/// Что делать с пользователем — родитель решает (окна и запросы живут в AdminUserView).
enum AdminUserAction {
    case write, profile, removePhoto, repReset, block, deactivate, restore, erase
}

struct AdminUserActions: View {
    let d: AdminUserData
    let run: (AdminUserAction) -> Void

    private var u: AdminUser { d.user }
    private var can: Bool { u.isAdmin != true && u.deletedAt == nil }

    var body: some View {
        VStack(spacing: 8) {
            Button { run(.write) } label: {
                HStack(spacing: 12) {
                    ToneTile(icon: "headphones", tone: .blue, size: 38)
                    Text("Написать").font(.on(16, .bold)).foregroundStyle(T.text)
                    Spacer(minLength: 8)
                    Text(supportNote).font(.on(13, .semibold)).foregroundStyle(d.support?.waiting == true ? T.accent : T.muted).lineLimit(1)
                }
                .padding(.leading, 12).padding(.trailing, 16).frame(minHeight: 60)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
            }
            .buttonStyle(PressStyle())
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 8) { ForEach(row, id: \.title) { t in tile(t, wide: row.count == 1) } }
                    .fixedSize(horizontal: false, vertical: true)
            }
            if u.isAdmin != true {
                if let at = u.deletedAt {
                    AdminBanner(title: "Профиль удалён навсегда \(Fmt.dayTime(at)).", text: "Личные данные стёрты, объявления удалены; платежи сохранены обезличенно.")
                } else {
                    dangerZone
                }
            }
        }
    }

    private var supportNote: String {
        guard let s = d.support else { return "ещё не писал" }
        return s.waiting ? "ждёт ответа" : "\(s.messages) \(Fmt.plural(s.messages, "сообщение", "сообщения", "сообщений"))"
    }

    private struct Tile { let action: AdminUserAction; let icon: String; let tone: Tone; let title: String; let sub: String; var red = false }
    private var tiles: [Tile] {
        var t = [Tile(action: .profile, icon: "eye.fill", tone: .teal, title: "Публичный профиль", sub: "как видят другие")]
        if u.avatar != nil { t.append(Tile(action: .removePhoto, icon: "photo.fill", tone: .purple, title: "Убрать фото", sub: "аватар нарушает правила")) }
        if can {
            t.append(Tile(action: .repReset, icon: "exclamationmark.triangle.fill", tone: .yellow, title: u.repReset == nil ? "Накрутка" : "Снять сброс",
                          sub: u.repReset == nil ? "сбросить репутацию" : "вернуть репутацию"))
            t.append(u.blocked == true
                     ? Tile(action: .block, icon: "checkmark", tone: .green, title: "Разблокировать", sub: "вернуть доступ")
                     : Tile(action: .block, icon: "lock.fill", tone: .red, title: "Заблокировать", sub: "с причиной", red: true))
        }
        return t
    }

    /// Плитки по две в ряд; последняя без пары — во всю ширину, значок слева.
    private var rows: [[Tile]] { stride(from: 0, to: tiles.count, by: 2).map { Array(tiles[$0..<min($0 + 2, tiles.count)]) } }

    @ViewBuilder private func tile(_ t: Tile, wide: Bool) -> some View {
        Button { run(t.action) } label: {
            Group {
                if wide {
                    HStack(spacing: 12) { ToneTile(icon: t.icon, tone: t.tone, size: 38); texts(t); Spacer(minLength: 0) }
                } else {
                    VStack(alignment: .leading, spacing: 10) { ToneTile(icon: t.icon, tone: t.tone, size: 38); texts(t) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.surface))
        }
        .buttonStyle(PressStyle())
    }

    private func texts(_ t: Tile) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t.title).font(.on(14.5, .bold)).foregroundStyle(t.red ? T.sale : T.text).lineLimit(2)
            Text(t.sub).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(2)
        }
    }

    private var dangerZone: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("УДАЛЕНИЕ ПРОФИЛЯ").font(.on(11.5, .bold)).kerning(1).foregroundStyle(T.muted).padding(.horizontal, 10).padding(.top, 8).padding(.bottom, 4)
            if let at = u.deactivatedAt {
                zoneRow(.restore, icon: "clock.fill", tone: .gray, title: "Восстановить", sub: "временно удалён \(Fmt.dayTime(at))")
            } else {
                zoneRow(.deactivate, icon: "clock.fill", tone: .gray, title: "Удалить временно", sub: "можно восстановить")
            }
            Divider().overlay(T.line).padding(.horizontal, 10)
            zoneRow(.erase, icon: "trash.fill", tone: .red, title: "Удалить навсегда", sub: "личные данные стираются", red: true)
        }
        .padding(6)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(Color(hex: 0xD23F33).opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        .padding(.top, 8)
    }

    private func zoneRow(_ a: AdminUserAction, icon: String, tone: Tone, title: String, sub: String, red: Bool = false) -> some View {
        Button { run(a) } label: {
            HStack(spacing: 12) {
                ToneTile(icon: icon, tone: tone, size: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.on(14.5, .bold)).foregroundStyle(red ? T.sale : T.text)
                    Text(sub).font(.on(12.5)).foregroundStyle(T.muted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.faint)
            }
            .padding(10).contentShape(Rectangle())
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

/// Красная плашка-предупреждение (banner danger сайта).
struct AdminBanner: View {
    let title: String
    var text: String? = nil
    var body: some View {
        (Text(title).font(.on(14, .bold)) + Text(text.map { " " + $0 } ?? "").font(.on(14)))
            .foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.danger.opacity(0.1)))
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
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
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
