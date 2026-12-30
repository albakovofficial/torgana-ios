import SwiftUI

// Удаление аккаунта (28.12, порядок «как в Инстаграме» — владелец; на сайте — account-delete.js): скрыть на время или
// удалить — причина, пароль, точная дата; 30 дней можно войти и передумать.
struct LeaveSheet: View {
    enum Step: Hashable { case pick, hide, why, sure }
    /// С чего начать: pick — с выбора, why — профиль уже скрыт, человек решил удалить.
    let start: Step
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @State private var step: Step
    @State private var reason = ""
    @State private var proof = ""
    @State private var busy = false
    @State private var error: String?
    private let at = (Date().timeIntervalSince1970 + 30 * 86400) * 1000

    init(start: Step = .pick) {
        self.start = start
        var first = start
        #if DEBUG   // снимки CI: «/settings#sheet-leave», «#sheet-why», «#sheet-sure»
        switch UserDefaults.standard.string(forKey: "sheet") { case "why": first = .why; case "sure": first = .sure; default: break }
        #endif
        _step = State(initialValue: first)
    }

    /// Раньше входил через Apple и пароль ещё не задал — подтверждает словом.
    private var word: Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "sheet") == "sure" { return false }   // снимок CI — шаг с паролем
        #endif
        return app.me?.oauth?.contains("apple") == true
    }
    private var ready: Bool { word ? proof.trimmingCharacters(in: .whitespaces).uppercased() == "УДАЛИТЬ" : !proof.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch step {
            case .pick: pick
            case .hide: hide
            case .why: why
            case .sure: sure
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FitSheet())
        .interactiveDismissDisabled(busy)
    }

    private func go(_ s: Step) { error = nil; withAnimation(.snappy(duration: 0.28)) { step = s } }
    private func title(_ t: String) -> some View { Text(t).font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true) }
    private func note(_ t: String) -> some View { Text(t).font(.on(15)).foregroundStyle(T.muted).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(.top, 6) }

    @ViewBuilder private var pick: some View {
        title("Скрыть или удалить?")
        VStack(spacing: 8) {
            PickRow(icon: "eye.slash.fill", tone: .gray, title: "Скрыть на время", sub: "Профиль и объявления никто не увидит. Вернётесь — всё будет как было") { go(.hide) }
            PickRow(icon: "trash.fill", tone: .red, title: "Удалить аккаунт", sub: "Скроется сразу, через 30 дней сотрётся навсегда. До этого можно передумать", red: true) { go(.why) }
        }
        .padding(.top, 14)
        Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft)).padding(.top, 14)
    }

    @ViewBuilder private var hide: some View {
        title("Скрыть профиль?")
        note("Профиль и объявления исчезнут для других, вы выйдете на всех устройствах. Вернуться можно в любой день: войдите и нажмите «Вернуть профиль».")
        pair("Скрыть", kind: .dark, on: true) {
            _ = try await API.shared.post("/api/me/deactivate", [String: String](), as: JSONValue.self)
            await left { app.show("Профиль скрыт. Чтобы вернуться — просто войдите") }
        }
    }

    @ViewBuilder private var why: some View {
        title("Почему уходите?")
        note("Ответ увидит только команда Торганы.")
        VStack(spacing: 8) {
            ForEach(app.config?.leaveReasons ?? ["Другая причина"], id: \.self) { r in PickRow(title: r) { reason = r; go(.sure) } }
        }
        .padding(.top, 14)
        Button(start == .pick ? "Назад" : "Отмена") { if start == .pick { go(.pick) } else { dismiss() } }.buttonStyle(TButton(kind: .soft)).padding(.top, 14)
    }

    @ViewBuilder private var sure: some View {
        HStack(spacing: 16) {
            DayTile(at: at)
            VStack(alignment: .leading, spacing: 3) {
                title("Удалится \(Fmt.date(at))")
                Text("Есть 30 дней, чтобы передумать").font(.on(15)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        VStack(alignment: .leading, spacing: 12) {
            fact("eye.slash", "Профиль и объявления исчезнут сразу")
            fact("arrow.uturn.backward", "До \(Fmt.date(at)) можно войти и отменить — всё вернётся")
            fact("trash", "Потом сотрутся объявления, фото, избранное и данные профиля")
        }
        .padding(.top, 18)
        Text(word ? "Напишите УДАЛИТЬ" : "Пароль от аккаунта").font(.on(14, .semibold)).foregroundStyle(T.text).padding(.top, 20).padding(.bottom, 7)
        Group {
            if word { TextField("", text: $proof).textInputAutocapitalization(.characters).autocorrectionDisabled() } else { SecureField("", text: $proof).textContentType(.password) }
        }
        .modifier(InputBox()).accessibilityLabel(word ? "Напишите УДАЛИТЬ" : "Пароль от аккаунта").accessibilityIdentifier("leave-proof")
        .onChange(of: proof) { _, _ in error = nil }
        if let error { Text(error).font(.on(14, .semibold)).foregroundStyle(T.danger).padding(.top, 8) }
        if !word { Button("Забыли пароль?") { dismiss(); nav.push(.forgot) }.font(.on(14, .semibold)).foregroundStyle(T.accent).buttonStyle(QuietStyle()).padding(.top, 10) }
        pair("Удалить аккаунт", kind: .red, on: ready) {
            let body = word ? ["reason": reason, "confirm": "УДАЛИТЬ"] : ["reason": reason, "password": proof]
            let r = try await API.shared.post("/api/me/erase", body, as: Erased.self)
            let day = r.deleteAt ?? at
            await left { app.goneDay = GoneDay(at: day) }
        }
    }

    private struct Erased: Decodable { let deleteAt: Double? }
    private func fact(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(T.muted).frame(width: 20)
            Text(text).font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// «Назад» и само действие; ошибка — под полем.
    private func pair(_ name: String, kind: TButton.Kind, on: Bool, act: @escaping @MainActor () async throws -> Void) -> some View {
        HStack(spacing: 10) {
            Button("Назад") { go(step == .hide ? .pick : .why) }.buttonStyle(TButton(kind: .soft))
            Button {
                busy = true; error = nil
                Task {
                    do { try await act() } catch { if !error.isCancellation { Haptic.error(); self.error = error.userMessage() } }
                    busy = false
                }
            } label: { if busy { ProgressView().tint(.white) } else { Text(name).lineLimit(1).minimumScaleFactor(0.8) } }
                .buttonStyle(TButton(kind: kind)).disabled(!on || busy)
        }
        .padding(.top, 20)
    }

    /// Сервер уже вышел на всех устройствах: закрыть окно, убрать аккаунт из списка, показать, что вышло.
    private func left(_ then: @escaping @MainActor () -> Void) async {
        let app = self.app
        dismiss()
        try? await Task.sleep(for: .milliseconds(450))
        await PushManager.shared.forget()
        await app.refreshMe()
        if app.me == nil { Nav.shared.open(path: "/") }
        Haptic.success()
        then()
    }
}

/// Листок календаря: день, когда аккаунт сотрётся.
struct DayTile: View {
    let at: Double
    var size: CGFloat = 84
    var body: some View {
        let p = Fmt.date(at).split(separator: " ").map(String.init)
        VStack(spacing: size * 0.02) {
            Text(p.first ?? "").font(.on(size * 0.42, .heavy)).monospacedDigit()
            Text(p.last ?? "").font(.on(size * 0.155, .semibold))
        }
        .foregroundStyle(T.danger)
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: size * 0.31, style: .continuous).fill(T.dangerSoft))
        .accessibilityElement(children: .ignore).accessibilityLabel(Fmt.date(at))
    }
}

/// Строка-выбор: плитка, название, пояснение (pickRow сайта). Она же — в удалении модератором.
struct PickRow: View {
    var icon = ""
    var tone: Tone = .gray
    let title: String
    var sub = ""
    var red = false
    let act: () -> Void

    var body: some View {
        Button { Haptic.select(); act() } label: {
            HStack(spacing: 12) {
                if !icon.isEmpty { ToneTile(icon: icon, tone: tone, size: 38) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.on(15.5, .bold)).foregroundStyle(red ? T.sale : T.text)
                    if !sub.isEmpty { Text(sub).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 14).padding(.vertical, icon.isEmpty ? 15 : 13)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.sunken))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
    }
}

/// После удаления: точный день и что делать, если передумал.
struct GoneSheet: View {
    let at: Double
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                DayTile(at: at)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Аккаунт удалится \(Fmt.date(at))").font(.on(22, .heavy)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                    Text("Его уже никто не видит").font(.on(15)).foregroundStyle(T.muted)
                }
            }
            Text("Передумаете — войдите до этого дня и нажмите «Отменить удаление». Дату отправили и на почту.")
                .font(.on(15.5)).foregroundStyle(T.text).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            Button("Понятно") { dismiss() }.buttonStyle(TButton(kind: .dark))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(FitSheet())
    }
}
