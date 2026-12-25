import SwiftUI

// «Идеи и предложения» (25.12, владелец; на сайте — ideas.js): карточка в меню ≡ и окно «Что улучшить в Торгане?».
// Идея приходит в чат поддержки (POST /api/ideas) — там команда и отвечает.

struct IdeaCard: View {
    let open: () -> Void

    var body: some View {
        Button { Haptic.select(); open() } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Идеи и предложения").font(.on(17, .heavy)).foregroundStyle(T.text)
                    Text("Что улучшить в Торгане? Читаем каждую").font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 5) {
                        Text("Предложить").font(.on(14, .bold))
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(.white).padding(.leading, 16).padding(.trailing, 13).frame(height: 36)
                    .background(Capsule().fill(T.accentFill)).padding(.top, 8)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                IdeaBulb(height: 92)
            }
            .padding(.leading, 18).padding(.trailing, 14).padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.accentSoft))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// Объёмная лампочка — картинка своя, как у разделов.
struct IdeaBulb: View {
    let height: CGFloat
    var body: some View {
        if let pic = SectionPic.sub("idea") { Image(uiImage: pic).resizable().scaledToFit().frame(height: height).accessibilityHidden(true) }
    }
}

struct IdeaSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var topics: Set<String> = []
    @State private var text = ""
    @State private var busy = false
    @State private var error: String?

    private struct Idea: Encodable { let topics: [String]; let text: String }
    /// Тема → иконка на плитке (на сайте те же — ideas.js).
    private static let icons = ["Поиск": "magnifyingglass", "Подача": "plus.circle", "Чат": "bubble.left", "Фото и видео": "camera", "Скорость": "bolt", "Внешний вид": "eye"]
    private var all: [String] { app.config?.ideaTopics ?? [] }
    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                IdeaBulb(height: 84)
                Text("Что улучшить в Торгане?").font(.on(23, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center).padding(.top, 8)
                Text("Выберите темы и расскажите, чего не хватает").font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(.top, 4)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 3), spacing: 9) { ForEach(all, id: \.self) { t in tile(t) } }.padding(.top, 18)
                TextField("Например: хочу сохранять поиск по району", text: $text, axis: .vertical)
                    .lineLimit(4...8)
                    .modifier(InputBox(multiline: true))
                    .onChange(of: text) { _, v in if v.count > 1500 { text = String(v.prefix(1500)) }; error = nil }
                    .padding(.top, 16)
                Text(error ?? "Ответим в чате поддержки").font(.on(13)).foregroundStyle(error == nil ? T.muted : T.danger)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.top, 8)
                Button { send() } label: { if busy { ProgressView().tint(.white) } else { Text("Отправить") } }
                    .buttonStyle(TButton(kind: .accent)).disabled(busy || (trimmed.isEmpty && topics.isEmpty)).padding(.top, 16)
                Button("Позже") { dismiss() }.buttonStyle(TButton(kind: .soft)).padding(.top, 8)
            }
            .padding(20).padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func tile(_ t: String) -> some View {
        let on = topics.contains(t), shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button { Haptic.select(); if on { topics.remove(t) } else { topics.insert(t) } } label: {
            VStack(spacing: 8) {
                Image(systemName: Self.icons[t] ?? "sparkles").font(.system(size: 22, weight: .semibold)).foregroundStyle(on ? .white : T.accent).frame(height: 26)
                Text(t).font(.on(13.5, .semibold)).foregroundStyle(on ? .white : T.text).lineLimit(1).minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 88)
            .background { if on { shape.fill(T.accentFill) } else { shape.fill(T.raisedSm) } }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func send() {
        busy = true
        Task {
            do {
                let _: JSONValue = try await API.shared.post("/api/ideas", Idea(topics: all.filter(topics.contains), text: trimmed))
                Haptic.success()
                dismiss()
                app.show("Спасибо! Прочитаем и ответим в чате поддержки")
            } catch { if !error.isCancellation { self.error = error.userMessage() } }
            busy = false
        }
    }
}
