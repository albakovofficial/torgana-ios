import SwiftUI

// Код не пришёл (28.12, владелец): под клетками кода — «Проверьте «Спам» и адрес» и «Написать в поддержку». Аккаунта ещё нет,
// поэтому переписка — своя (/api/guest/support, на сайте — guest-support.js); после регистрации она остаётся в «Сообщениях».

/// Писал ли человек в поддержку до входа и ответили ли ему.
@MainActor
final class GuestDesk: ObservableObject {
    static let shared = GuestDesk()
    @Published private(set) var wrote = false
    @Published private(set) var answered = false

    /// Чат открыт: ответы прочитаны.
    func seen(any: Bool) {
        if any != wrote { wrote = any }
        if answered { answered = false }
    }

    /// Человек на экране с кодом: не ответила ли поддержка.
    func peek() async {
        guard wrote, let r: JSONValue = try? await API.shared.get("/api/guest/support", query: ["peek": "1"]) else { return }
        let now = (r["unread"]?.int ?? 0) > 0
        if now != answered { answered = now; if now { Haptic.success() } }
    }
}

/// Строки помощи под подсказкой шага с кодом.
struct CodeHelp: View {
    let step: FigStep
    /// Перед тем как открыть чат, — убрать клавиатуру карточки.
    let leave: () -> Void
    @ObservedObject private var desk = GuestDesk.shared
    @State private var open = false

    var body: some View {
        VStack(spacing: 5) {
            Text("Проверьте «Спам» и адрес: нет ли опечатки").font(.on(13.5)).foregroundStyle(T.muted)
            Button {
                leave()
                if let act = step.desk { act() } else { open = true }
            } label: {
                HStack(spacing: 6) {
                    if desk.answered { Circle().fill(T.danger).frame(width: 8, height: 8) }
                    Image(systemName: "headphones").font(.system(size: 13, weight: .semibold))
                    Text(desk.answered ? "Поддержка ответила" : desk.wrote ? "Открыть чат с поддержкой" : "Написать в поддержку").font(.on(13.5, .semibold))
                }
                .foregroundStyle(T.accent).contentShape(Rectangle().inset(by: -12))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("auth-support")
        }
        .task {
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(12)); if !open { await desk.peek() } }
        }
        .sheet(isPresented: $open) {
            ChatView(kind: .guest(email: step.sub, name: step.who)).padding(.top, 10).presentationDragIndicator(.visible)
        }
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "sheet") == "desk" { open = true } }   // снимок CI
        #endif
    }
}
