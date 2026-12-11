import SwiftUI

// 1.75.0: защита переписки — как на сайте (chat-safety.js). Предупреждение под сообщением собеседника считает сервер;
// строки и сообщения «Поддержки Торганы»; «Позвать поддержку» и «Пожаловаться на сообщение»; «Чат закрыт».

/// Предупреждение под сообщением собеседника. onHelp и onReport — кнопки под ним (только у последнего предупреждения;
/// «Позвать поддержку» — пока её не позвали).
struct RiskCard: View {
    let risk: MessageRisk
    var onHelp: (() -> Void)?
    var onReport: (() -> Void)?

    private var danger: Bool { ["link", "card", "code"].contains(risk.k) }
    private var icon: String {
        switch risk.k {
        case "link": "link"
        case "card": "creditcard"
        case "messenger": "bubble.left.and.bubble.right"
        case "held": "lock"
        default: "exclamationmark.shield"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: icon).font(.system(size: 14, weight: .semibold)).padding(.top, 1)
                Text(risk.text).font(.on(13)).lineSpacing(1.5).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(danger ? T.danger : T.warn)
            .padding(.horizontal, 12).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(danger ? T.dangerSoft : T.warnSoft))
            if onHelp != nil || onReport != nil {
                HStack(spacing: 8) {
                    if let onHelp { chip("Позвать поддержку", icon: "checkmark.shield", tint: T.accent, weight: .bold, action: onHelp) }
                    if let onReport { chip("Пожаловаться", icon: "flag", tint: T.text2, weight: .semibold, action: onReport) }
                }
                .fixedSize()   // кнопки — по ширине подписи, в одну строку
            }
        }
        .frame(maxWidth: 330, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }

    private func chip(_ title: String, icon: String, tint: Color, weight: Font.Weight, action: @escaping () -> Void) -> some View {
        Button { Haptic.tap(); action() } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                Text(title).font(.on(13.5, weight))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 13).frame(height: 36)
            .background(Capsule().fill(T.card))
            .overlay(Capsule().strokeBorder(T.line))
        }
        .buttonStyle(.plain)
    }
}

/// Строка посередине переписки: «Вы позвали поддержку» (с причиной), «Поддержка Торганы подключилась», блокировка.
struct SysLine: View {
    let message: Message

    var body: some View {
        let support = message.support == true
        VStack(spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                if support { Verified(size: 13).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 } }
                // Одним текстом: длинная строка переносится вместе со временем
                Text("\(Text(message.body ?? "").font(.on(12.5, .semibold)).foregroundStyle(support ? T.accent : T.text2)) · \(Fmt.time(message.createdAt))")
                    .font(.on(12.5)).foregroundStyle(T.muted)
            }
            if let n = message.note { Text(n).font(.on(12.5)).foregroundStyle(T.muted) }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// Сообщение поддержки в переписке по объявлению: подпись с галочкой, «Видят оба участника».
struct SupportBubble: View {
    let message: Message

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Image("SupportAvatar").resizable().frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text("Поддержка Торганы").font(.on(13, .bold)).foregroundStyle(T.accent)
                    Verified(size: 14)
                }
                Text(message.body ?? "").font(.on(16)).foregroundStyle(T.text).lineSpacing(2).textSelection(.enabled)
                HStack(spacing: 4) {
                    Image(systemName: "eye").font(.system(size: 10, weight: .semibold))
                    Text("Видят оба участника")
                    Spacer(minLength: 10)
                    Text(Fmt.time(message.createdAt))
                }
                .font(.on(11.5)).foregroundStyle(T.muted)
            }
            .padding(.horizontal, 13).padding(.top, 10).padding(.bottom, 8)
            .background(UnevenRoundedRectangle(topLeadingRadius: 20, bottomLeadingRadius: 6, bottomTrailingRadius: 20, topTrailingRadius: 20, style: .continuous).fill(T.accentSoft))
            Spacer(minLength: 40)
        }
    }
}

/// Метка в шапке вместо строки репутации: «Ждём поддержку» или «В чате поддержка».
struct HelpPill: View {
    let state: String

    var body: some View {
        let inChat = state == "in"
        HStack(spacing: 4) {
            Image(systemName: inChat ? "checkmark.shield.fill" : "clock.fill").font(.system(size: 10, weight: .bold))
            Text(inChat ? "В чате поддержка" : "Ждём поддержку").font(.on(12, .bold))
        }
        .foregroundStyle(inChat ? T.accent : T.warn)
        .padding(.horizontal, 9).frame(height: 22)
        .background(Capsule().fill(inChat ? T.accentSoft : T.warnSoft))
    }
}

/// Над полем ввода, пока поддержка не подключилась.
struct HelpWaitBanner: View {
    var body: some View {
        HStack(spacing: 12) {
            Image("SupportAvatar").resizable().frame(width: 34, height: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Поддержка скоро подключится").font(.on(14.5, .bold)).foregroundStyle(T.text)
                Text("Обычно — за 15 минут. Пока не платите и не переходите по ссылкам.").font(.on(12.5)).foregroundStyle(T.text2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.accentSoft))
        .padding(.horizontal, 12).padding(.bottom, 6)
    }
}

/// Вместо поля ввода, когда собеседника заблокировал модератор.
struct ChatClosedBar: View {
    let text: String

    var body: some View {
        VStack(spacing: 4) {
            Label("Чат закрыт", systemImage: "lock.fill").font(.on(14.5, .semibold)).foregroundStyle(T.muted)
            Text(text).font(.on(12.5)).foregroundStyle(T.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(14)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.surface))
        .padding(.horizontal, 12).padding(.vertical, 8)
    }
}

/// Причины чипами: выбрана одна.
private struct ReasonChips: View {
    let reasons: [String]
    @Binding var picked: String

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(reasons, id: \.self) { r in
                let on = r == picked
                Button { picked = r; Haptic.soft() } label: {
                    Text(r).font(.on(14, .semibold)).foregroundStyle(on ? .white : T.text)
                        .padding(.horizontal, 13).frame(height: 36)
                        .background(Capsule().fill(on ? AnyShapeStyle(T.grad) : AnyShapeStyle(T.surface)))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// Кнопка внизу окна: пока ждём ответа — колёсико.
private struct SheetAction: View {
    let title: String
    let kind: TButton.Kind
    let action: () async -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false

    var body: some View {
        Button { Task { busy = true; if await action() { dismiss() }; busy = false } } label: {
            if busy { ProgressView().tint(.white) } else { Text(title) }
        }
        .buttonStyle(TButton(kind: kind))
        .disabled(busy)
    }
}

/// «Позвать поддержку»: что будет дальше, причина, кнопка.
struct HelpSheet: View {
    let name: String
    let reasons: [String]
    let onCall: (String) async -> Bool
    @State private var reason: String

    init(name: String, reasons: [String], onCall: @escaping (String) async -> Bool) {
        self.name = name
        self.reasons = reasons
        self.onCall = onCall
        _reason = State(initialValue: reasons.first ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image("SupportAvatar").resizable().frame(width: 44, height: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Позвать поддержку").font(.on(21, .heavy)).foregroundStyle(T.text)
                    Text("Отвечаем обычно за 15 минут, круглосуточно").font(.on(13)).foregroundStyle(T.muted)
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                step("eye", "Сотрудник поддержки увидит эту переписку")
                step("bubble.left", "Подключится к чату — его сообщения увидите вы оба")
                step("checkmark.shield", "Если это обман — заблокирует аккаунт и предупредит других")
            }
            ReasonChips(reasons: reasons, picked: $reason)
            Text("\(name) увидит, что вы позвали поддержку. Платить и переходить по ссылкам пока не нужно.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            SheetAction(title: "Позвать поддержку", kind: .accent) { await onCall(reason) }
        }
        .padding(20).padding(.top, 8)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.height(590)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func step(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(T.accent)
                .frame(width: 28, height: 28).background(Circle().fill(T.accentSoft))
            Text(text).font(.on(14.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
    }
}

/// «Пожаловаться на сообщение»: цитата, причина, кнопка.
struct MessageReportSheet: View {
    let message: Message
    let reasons: [String]
    let onSend: (String) async -> Bool
    @State private var reason: String

    init(message: Message, reasons: [String], onSend: @escaping (String) async -> Bool) {
        self.message = message
        self.reasons = reasons
        self.onSend = onSend
        _reason = State(initialValue: reasons.first ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Пожаловаться на сообщение").font(.on(22, .heavy)).foregroundStyle(T.text)
            Text(message.body.flatMap { $0.isEmpty ? nil : $0 } ?? "Сообщение без текста")
                .font(.on(14.5)).foregroundStyle(T.text2).lineLimit(4)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.surface))
            Text("Что не так?").font(.on(14, .bold)).foregroundStyle(T.text)
            ReasonChips(reasons: reasons, picked: $reason)
            Text("Модератор посмотрит переписку и примет меры. Если нужна помощь прямо сейчас — позовите поддержку в чат.")
                .font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            SheetAction(title: "Пожаловаться", kind: .red) { await onSend(reason) }
        }
        .padding(20).padding(.top, 8)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.height(560)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }
}
