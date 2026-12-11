import SwiftUI

// 1.75.0: защита переписки — как на сайте (chat-safety.js). Предупреждение под сообщением собеседника считает сервер;
// строки и сообщения «Поддержки Торганы»; «Позвать поддержку», если не могут решить спор; «Чат закрыт».
// 1.76.0: ссылки в тексте кликаются (Message.links нашёл сервер), перед переходом — ещё одно предупреждение.

/// Предупреждение под сообщением собеседника. onHelp — кнопка «Позвать поддержку» под ним (только у последнего
/// предупреждения и пока поддержку не позвали).
struct RiskCard: View {
    let risk: MessageRisk
    var onHelp: (() -> Void)?

    private var danger: Bool { ["link", "card", "code"].contains(risk.k) }
    private var icon: String {
        switch risk.k {
        case "link": "link"
        case "card": "creditcard"
        case "messenger": "bubble.left.and.bubble.right"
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
            if let onHelp {
                Button { Haptic.tap(); onHelp() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield").font(.system(size: 13, weight: .semibold))
                        Text("Позвать поддержку").font(.on(13.5, .bold))
                    }
                    .foregroundStyle(T.accent)
                    .padding(.horizontal, 13).frame(height: 36)
                    .background(Capsule().fill(T.card))
                    .overlay(Capsule().strokeBorder(T.line))
                }
                .buttonStyle(.plain)
                .fixedSize()
            }
        }
        .frame(maxWidth: 330, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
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

/// Текст сообщения: ссылки из links кликаются, но не открываются сразу — onLink показывает предупреждение.
struct MessageText: View {
    let text: String
    let links: [String]?
    let mine: Bool
    let onLink: @MainActor (URL) -> Void

    var body: some View {
        Text(attributed)
            .font(.on(16)).foregroundStyle(mine ? .white : T.text).tint(mine ? .white : T.accent)
            .lineSpacing(2).textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { [onLink] url in
                MainActor.assumeIsolated { onLink(url) }   // ссылку нажали — это главный поток
                return .handled
            })
    }

    private var attributed: AttributedString {
        var s = AttributedString(text)
        var from = s.startIndex
        for link in links ?? [] {
            let href = link.lowercased().hasPrefix("http") ? link : "https://" + link
            guard let r = s[from...].range(of: link), let url = URL(string: href) else { continue }
            s[r].link = url
            s[r].underlineStyle = .single
            from = r.upperBound
        }
        return s
    }
}

/// Перед переходом по ссылке из переписки: чей сайт и чего там не делать.
struct LeaveSiteSheet: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "link").font(.system(size: 18, weight: .semibold)).foregroundStyle(T.warn)
                    .frame(width: 44, height: 44).background(Circle().fill(T.warnSoft))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Переход на другой сайт").font(.on(21, .heavy)).foregroundStyle(T.text)
                    Text(url.host() ?? url.absoluteString).font(.on(13.5, .bold)).foregroundStyle(T.muted).lineLimit(1)
                }
            }
            Text("Этот сайт не относится к Торгане, и мы его не проверяли.")
                .font(.on(14.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            Text("Торгана настоятельно не рекомендует переходить по чужим ссылкам.")
                .font(.on(14.5, .bold)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 12) {
                tip("Не вводите данные карты и коды из СМС")
                tip("Не платите заранее — платите при встрече, когда увидите товар")
                tip("Оплата «по ссылке» от продавца — частая уловка мошенников")
            }
            Spacer(minLength: 0)
            Button("Остаться") { dismiss() }.buttonStyle(TButton(kind: .accent))
            Button("Перейти") { dismiss(); openURL(url) }.buttonStyle(TButton(kind: .soft))
        }
        .padding(20).padding(.top, 8)
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.height(590)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(28)
    }

    private func tip(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle").font(.system(size: 12, weight: .semibold)).foregroundStyle(T.warn)
                .frame(width: 28, height: 28).background(Circle().fill(T.warnSoft))
            Text(text).font(.on(14.5)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
    }
}

/// Сообщение поддержки в переписке по объявлению: подпись с галочкой, «Видят оба участника».
struct SupportBubble: View {
    let message: Message
    let onLink: @MainActor (URL) -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Image("SupportAvatar").resizable().frame(width: 30, height: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text("Поддержка Торганы").font(.on(13, .bold)).foregroundStyle(T.accent)
                    Verified(size: 14)
                }
                MessageText(text: message.body ?? "", links: message.links, mine: false, onLink: onLink)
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
