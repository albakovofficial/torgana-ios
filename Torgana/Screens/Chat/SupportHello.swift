import SwiftUI

/// Пустая переписка с поддержкой: приветствие и готовые вопросы — как на сайте (supportWelcome в chat-view.js).
struct SupportHello: View {
    let guest: Bool
    let pick: (String) -> Void

    private var topics: [String] {
        if guest { return ["Не приходит код", "Ошибка в почте", "Не могу войти"] }
        if AppState.shared.me?.deactivatedAt != nil { return ["Почему удалили аккаунт?", "Прошу вернуть аккаунт", "Сотрите мои данные"] }
        return ["Почему отклонили объявление?", "Не приходит письмо", "Подозреваю мошенника", "Как удалить аккаунт?"]
    }

    private var hello: String {
        let name = (AppState.shared.me?.name ?? "").trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? "Здравствуйте!" : "Здравствуйте, \(name)!"
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Image("SupportAvatar").resizable().frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 12) {
                Text(hello).fontWeight(.bold) + Text(" Это поддержка Торганы. Напишите вопрос — ответит человек, а не бот. Никогда не сообщайте пароль и коды из писем и СМС — мы их не спрашиваем.")
                FlowLayout(spacing: 6) {
                    ForEach(topics, id: \.self) { t in
                        Button { pick(t); Haptic.select() } label: {
                            Text(t).font(.on(13.5, .semibold)).foregroundStyle(T.accent)
                                .padding(.horizontal, 12).frame(height: 34).background(Capsule().fill(T.accentSoft))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 6, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous).fill(T.raisedSm))
            Spacer(minLength: 24)
        }
        .padding(.vertical, 8)
    }
}
