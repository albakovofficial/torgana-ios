import SwiftUI

// Пузыри переписки: текст, вложения, цитата, время и меню по долгому нажатию.
extension ChatView {
    // MARK: пузырь: свои — фирменный градиент, белый текст, угол 6 внизу справа; чужие — серые, угол 6 внизу слева; 16/400
    @ViewBuilder func bubble(_ m: Message, first: Bool = true, last: Bool = true) -> some View {
        if m.kind == "offer", let oid = m.offerId, let o = chat.offers.first(where: { $0.id == oid }) {
            OfferCard(offer: o, mine: m.mine, role: chat.data?.conversation?.staff == true ? "staff" : chat.data?.conversation?.role ?? "") { action in
                if action == "counter" { counterFor = o } else { Task { await chat.act(o, action) } }
            }
            .frame(maxWidth: .infinity, alignment: m.mine ? .trailing : .leading)
        } else {
            VStack(alignment: .trailing, spacing: 4) {
                // Время — сбоку от пузыря, на уровне нижней строки (владелец 18.12): у своих слева, у чужих справа.
                HStack(alignment: .bottom, spacing: 6) {
                    if m.mine { Spacer(minLength: 8); stamp(m) }
                    message(m, first: first, last: last)
                    .contentShape(bubbleShape(m.mine, first: first, last: last))
                    .onTapGesture { if m.sendState == .failed { chat.retry(m) } }
                    // Своё превью меню: переписка перевёрнута, а снимок пузыря по умолчанию вышел бы вверх ногами.
                    .contextMenu {
                        if m.sendState == .failed {
                            Button { chat.retry(m) } label: { Label("Отправить ещё раз", systemImage: "arrow.clockwise") }
                            Button(role: .destructive) { chat.discard(m) } label: { Label("Удалить", systemImage: "trash") }
                        } else if m.sendState == .waiting {
                            Button(role: .destructive) { chat.discard(m) } label: { Label("Не отправлять", systemImage: "xmark") }
                        } else if m.sendState == nil {
                            if !kind.desk { Button { chat.editing = nil; chat.replyTo = m; focused = true } label: { Label("Ответить", systemImage: "arrowshape.turn.up.left") } }
                            if chat.canEdit(m) { Button { startEdit(m) } label: { Label("Изменить", systemImage: "pencil") } }
                        }
                        if let b = m.body, !b.isEmpty { Button { UIPasteboard.general.string = b; Haptic.tap() } label: { Label("Копировать", systemImage: "doc.on.doc") } }
                    } preview: {
                        message(m, first: true, last: true).frame(maxWidth: 320)
                    }
                    .modifier(SwipeToReply(enabled: !kind.desk && m.sendState == nil) { chat.replyTo = m; focused = true })
                    if !m.mine { stamp(m); Spacer(minLength: 20) }
                }
                if m.sendState == .failed {
                    Label("Не отправлено · нажмите, чтобы повторить", systemImage: "exclamationmark.circle.fill")
                        .font(.on(12, .semibold)).foregroundStyle(T.danger).labelStyle(TightLabel())
                }
            }
        }
    }

    /// Время рядом с пузырём: «изм.» у поправленного; у своих — часы (отправляется), знак ошибки или галочки.
    func stamp(_ m: Message) -> some View {
        HStack(spacing: 4) {
            Text((m.editedAt != nil ? "изм. · " : "") + Fmt.time(m.createdAt)).font(.on(11)).monospacedDigit().foregroundStyle(T.muted)
                .accessibilityLabel((m.editedAt != nil ? "изменено, " : "") + Fmt.time(m.createdAt))
            if m.sendState == .sending || m.sendState == .waiting {
                Image(systemName: "clock").font(.system(size: 10, weight: .semibold)).foregroundStyle(T.muted)
                    .accessibilityLabel(m.sendState == .waiting ? "Ждёт сети" : "Отправляется")
            } else if m.sendState == .failed {
                Image(systemName: "exclamationmark.circle.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(T.danger)
                    .accessibilityLabel("Не отправлено")
            } else if m.mine && !kind.desk {
                Ticks(read: m.id <= chat.readUpTo)
            }
        }
        .lineLimit(1).fixedSize().layoutPriority(1)
        .padding(.bottom, 5)
    }

    /// Стикер — без пузыря; остальное — пузырём.
    @ViewBuilder func message(_ m: Message, first: Bool, last: Bool) -> some View {
        if let s = m.sticker, Stickers.text[s] != nil { StickerView(id: s).opacity(m.sendState == .failed ? 0.6 : 1) } else { bubbleBody(m, first: first, last: last) }
    }

    func bubbleBody(_ m: Message, first: Bool, last: Bool) -> some View {
        BubbleStack(lastTrailing: m.by != nil) {
            if let r = m.reply {
                HStack(spacing: 8) {
                    Capsule().fill(m.mine ? Color.white.opacity(0.85) : T.accent).frame(width: 3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(r.mine == true ? "Вы" : (chat.data?.other?.name ?? "Собеседник")).font(.on(12, .semibold)).foregroundStyle(m.mine ? .white : T.accent)
                        Text(!(r.body ?? "").isEmpty ? r.body! : r.video == true ? "Видео" : r.file == true ? "Файл" : "Фото").font(.on(13)).foregroundStyle(m.mine ? Color.white.opacity(0.85) : T.text2).lineLimit(2)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let p = m.photo, let u = API.shared.media(p) {
                RemoteImage(url: u).frame(width: 220, height: 220).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .onTapGesture { openPhoto(p) }
                    .accessibilityLabel("Фото, открыть")
                    .accessibilityAddTraits(.isButton)
            }
            if let v = m.video, let u = API.shared.media(v) { VideoBubble(url: u) }
            if let f = m.file { FileBubble(file: f, mine: m.mine) }
            if m.auto == true {   // 1.1: автоответ магазина
                Label("Автоответ", systemImage: "bolt.fill").font(.on(11.5, .semibold)).foregroundStyle(m.mine ? Color.white.opacity(0.85) : T.muted)
            }
            if let b = m.body, !b.isEmpty {
                MessageText(text: b, links: m.links, mine: m.mine) { leaving = LeaveLink(url: $0) }
            }
            if let by = m.by {   // 1.1: кто из сотрудников ответил — видно только магазину
                Label("Ответ: \(by) · видно только магазину", systemImage: "person.2.fill").font(.on(11)).foregroundStyle(Color.white.opacity(0.8))
            }
        }
        .padding(.horizontal, 13).padding(.vertical, 9)
        .background(bubbleShape(m.mine, first: first, last: last).fill(m.mine ? MsgColor.fill(kind.desk ? "" : style.worn.msg) : AnyShapeStyle(T.raisedSm)))
        .opacity(m.sendState == .failed ? 0.75 : 1)
    }

    /// Пузырь: со стороны автора внутри группы углы меньше (8), у последнего — «хвостик» 6 внизу (как в Telegram).
    func bubbleShape(_ mine: Bool, first: Bool = true, last: Bool = true) -> UnevenRoundedRectangle {
        let top: CGFloat = first ? 20 : 8, bottom: CGFloat = last ? 6 : 8
        return UnevenRoundedRectangle(topLeadingRadius: mine ? 20 : top, bottomLeadingRadius: mine ? 20 : bottom,
                                      bottomTrailingRadius: mine ? bottom : 20, topTrailingRadius: mine ? top : 20, style: .continuous)
    }
}
