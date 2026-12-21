import SwiftUI

// Жалоба на объявление — те же причины, что у сайта.
struct ReportSheet: View {
    let listingId: Int
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @State private var text = ""
    @State private var sending = false

    static let reasons = ["Запрещённый товар или услуга", "Мошенничество", "Неверная цена или описание", "Товар уже продан",
                          "Чужие фото или подделка", "Оскорбления или спам", "Нарушены мои права (правообладатель)"]

    // 21.12: мягкий стиль — своя шапка, причины в приподнятой панели, подробности — вдавленное поле.
    var body: some View {
        VStack(spacing: 0) {
            SoftSheetHeader(title: "Пожаловаться", left: ("Отмена", { dismiss() }), right: ("Отправить", { Task { await send() } }))
                .disabled(sending)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SoftSectionTitle(text: "Что не так?")
                    VStack(spacing: 0) {
                        ForEach(Array(ReportSheet.reasons.enumerated()), id: \.offset) { n, r in
                            if n > 0 { SoftDivider() }
                            Button { reason = r; Haptic.select() } label: {
                                HStack(spacing: 10) {
                                    Text(r).font(.on(16, reason == r ? .semibold : .regular)).foregroundStyle(T.text).multilineTextAlignment(.leading)
                                    Spacer(minLength: 8)
                                    if reason == r { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(T.accent) }
                                }
                                .padding(.vertical, 14).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(reason == r ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16).panel(radius: 22, padding: 0)
                    SoftSectionTitle(text: "Подробности")
                    TextField("Например: просит предоплату на карту", text: $text, axis: .vertical)
                        .lineLimit(3...6).modifier(InputBox(multiline: true))
                    if reason.isEmpty { Text("Выберите причину — так модератор быстрее разберётся.").font(.on(13)).foregroundStyle(T.muted).padding(.top, 10).padding(.leading, 6) }
                }
                .padding(.horizontal, 16).padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationBackground(T.bg)
        .presentationDragIndicator(.visible)
    }

    private func send() async {
        guard !reason.isEmpty else { app.show("Выберите, что не так", bad: true); return }
        sending = true
        defer { sending = false }
        do {
            _ = try await API.shared.post("/api/listings/\(listingId)/report", ["reason": reason, "text": text], as: JSONValue.self)
            app.show("Спасибо! Модератор проверит объявление")
            Haptic.success()
            dismiss()
        } catch {
            app.fail(error)
        }
    }
}
