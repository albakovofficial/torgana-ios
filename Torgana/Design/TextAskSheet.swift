import SwiftUI

/// Окно «напишите текст и отправьте» — апелляция по объявлению, объяснение модератору по жалобе.
/// Заголовок, пояснение, поле (до limit символов, не короче min) и крупная кнопка. Ошибка сервера показывается
/// под полем, окно остаётся открытым — текст не теряется.
struct TextAskSheet: View {
    let title: String
    let text: String
    var placeholder = ""
    var button = "Отправить"
    var min = 5
    var limit = 1000
    let send: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var value = ""
    @State private var busy = false
    @State private var error: String?
    @FocusState private var focused: Bool

    init(title: String, text: String, placeholder: String = "", button: String = "Отправить", min: Int = 5, limit: Int = 1000,
         send: @escaping (String) async throws -> Void) {
        self.title = title
        self.text = text
        self.placeholder = placeholder
        self.button = button
        self.min = min
        self.limit = limit
        self.send = send
    }

    private var trimmed: String { value.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.on(22, .heavy)).foregroundStyle(T.text)
            Text(text).font(.on(14.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.top, 6)
            TextField(placeholder, text: $value, axis: .vertical)
                .lineLimit(5...9)
                .focused($focused)
                .modifier(InputBox(multiline: true))
                .padding(.top, 16)
                .onChange(of: value) { _, v in if v.count > limit { value = String(v.prefix(limit)) }; error = nil }
            HStack {
                if let error { Text(error).font(.on(13, .medium)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
                Spacer(minLength: 8)
                Text("\(value.count)/\(limit)").font(.on(12)).foregroundStyle(T.faint).monospacedDigit()
            }
            .padding(.top, 8).padding(.horizontal, 4)
            Spacer(minLength: 16)
            Button {
                busy = true
                Task {
                    do { try await send(trimmed); Haptic.success(); dismiss() }
                    catch { if !error.isCancellation { self.error = error.userMessage() } }
                    busy = false
                }
            } label: {
                if busy { ProgressView().tint(T.onInk) } else { Text(button) }
            }
            .buttonStyle(TButton(kind: .dark))
            .disabled(busy || trimmed.count < min)
            Button("Отмена") { dismiss() }.buttonStyle(TButton(kind: .soft)).padding(.top, 8)
        }
        .padding(20)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
        .onAppear { focused = true }
    }
}

/// Окно снизу по высоте содержимого.
struct FitSheet: ViewModifier {
    @State private var height: CGFloat = 420
    func body(content: Content) -> some View {
        // В прокрутке содержимое получает столько места, сколько ему нужно: с крупным шрифтом строки не налезают друг на друга.
        ScrollView {
            content
                .padding(.horizontal, 16).padding(.top, 26).padding(.bottom, 12)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(T.bg)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(30)
    }
}
