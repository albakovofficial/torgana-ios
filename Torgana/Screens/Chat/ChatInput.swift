import PhotosUI
import SwiftUI

// Низ переписки: быстрые ответы, поле ввода, вложения («+»), отправка и правка.
extension ChatView {
    // MARK: поле ввода (.chat-form): ₽ 44 (предложить цену), фото 48, поле со скруглением 24, отправка 48
    var composer: some View {
        VStack(spacing: 0) {
            if let closed = chat.safety?.closed {
                ChatClosedBar(text: closed)
            } else if chat.data?.block != nil {
                Label(chat.data?.block == "me" ? "Собеседник — в чёрном списке" : "Собеседник ограничил сообщения от вас", systemImage: "hand.raised.fill")
                    .font(.on(14, .medium)).foregroundStyle(T.danger)
                    .frame(maxWidth: .infinity).padding(14).background(T.surface)
            } else {
                if !asks.isEmpty || showMeet {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            if showMeet {
                                // Место встречи продавца — первой кнопкой (как на сайте, messages.js meetText).
                                Button { text = "Встретиться можно здесь: \(meetPlace)"; focused = true } label: {
                                    Label("Место встречи", systemImage: "mappin.and.ellipse").font(.on(13, .semibold)).foregroundStyle(T.accent)
                                        .padding(.horizontal, 12).frame(height: 34)
                                        .background(Capsule().fill(T.accentSoft))
                                }
                                .buttonStyle(.plain)
                            }
                            ForEach(asks, id: \.self) { t in
                                Button { text = t; asksUsed = true; focused = true } label: {
                                    Text(t).font(.on(13, .semibold)).foregroundStyle(T.accent)
                                        .padding(.horizontal, 12).frame(height: 34)
                                        .background(Capsule().fill(T.accentSoft))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    .padding(.top, 10)
                    .overlay(alignment: .top) { T.line.frame(height: 1) }
                }
                if let e = chat.editing {
                    HStack(spacing: 10) {
                        Image(systemName: "pencil").font(.system(size: 15, weight: .semibold)).foregroundStyle(T.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Изменение сообщения").font(.on(12, .semibold)).foregroundStyle(T.accent)
                            Text(e.body ?? "").font(.on(13)).foregroundStyle(T.text2).lineLimit(1)
                        }
                        Spacer()
                        Button { chat.editing = nil; text = "" } label: { Image(systemName: "xmark").foregroundStyle(T.muted) }.buttonStyle(QuietStyle())
                            .accessibilityLabel("Отменить изменение")
                    }
                    .padding(.horizontal, 16).padding(.top, 10)
                } else if let r = chat.replyTo {
                    HStack(spacing: 10) {
                        Image(systemName: "arrowshape.turn.up.left.fill").foregroundStyle(T.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.mine ? "Ответ себе" : "Ответ \(chat.data?.other?.name ?? "")").font(.on(12, .semibold)).foregroundStyle(T.accent)
                            Text(!(r.body ?? "").isEmpty ? r.body! : r.video != nil ? "Видео" : r.file.map { "📎 " + $0.name } ?? "Фото").font(.on(13)).foregroundStyle(T.text2).lineLimit(1)
                        }
                        Spacer()
                        Button { chat.replyTo = nil } label: { Image(systemName: "xmark").foregroundStyle(T.muted) }.buttonStyle(QuietStyle())
                            .accessibilityLabel("Не отвечать")
                    }
                    .padding(.horizontal, 16).padding(.top, 10)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    if kind.guest == nil, AppState.shared.me?.deactivatedAt == nil { Button {   // без аккаунта и с удалённым — только текст
                        focused = false
                        withAnimation(.spring(duration: 0.25)) { attachOpen.toggle() }
                    } label: {
                        Image(systemName: "plus").font(.system(size: 22, weight: attachOpen ? .semibold : .regular))
                            .foregroundStyle(attachOpen ? T.accent : T.muted)
                            .rotationEffect(.degrees(attachOpen ? 45 : 0))
                            .frame(width: 44, height: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(chat.pending != nil || chat.editing != nil)
                    .opacity(chat.pending != nil || chat.editing != nil ? 0.4 : 1)
                    .accessibilityLabel(attachOpen ? "Закрыть" : "Фото, видео, файл") }
                    TextField(prompt, text: $text, axis: .vertical)
                        .font(.on(16))
                        .lineLimit(1...5)
                        .focused($focused)
                        .padding(.leading, 16).padding(.trailing, kind.desk ? 16 : 46).padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
                        .overlay(alignment: .bottomTrailing) {
                            if !kind.desk, chat.editing == nil, style.my != nil {
                                Button { focused = false; attachOpen = false; Haptic.select(); withAnimation(.spring(duration: 0.28)) { stickersOpen.toggle() } } label: {
                                    Image(systemName: "face.smiling").font(.system(size: 20, weight: .medium)).foregroundStyle(stickersOpen ? T.accent : T.muted).frame(width: 40, height: 40)
                                        .background(Circle().fill(T.accentSoft).opacity(stickersOpen ? 1 : 0))
                                }
                                .buttonStyle(.plain).padding(2).accessibilityLabel(stickersOpen ? "Закрыть стикеры" : "Стикеры")
                            }
                        }
                    Button { send() } label: {
                        Image(systemName: chat.editing != nil ? "checkmark" : "arrow.up").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(T.accentRaised))
                            .opacity(canSend ? 1 : 0.4)
                            .scaleEffect(canSend ? 1 : 0.9)
                            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: canSend)
                    }
                    .buttonStyle(.plain)
                    .disabled(!canSend)
                    .accessibilityLabel(chat.editing != nil ? "Сохранить" : "Отправить")
                }
                .padding(.horizontal, 10).padding(.vertical, 8)
                if stickersOpen, style.my != nil {
                    StickerPanel { s in chat.enqueue(Stickers.text[s] ?? "", sticker: s) }.transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .background(T.bg)
    }

    // MARK: плитки над «+» (вариант B): значок с градиентом, название, подсказка
    var attachMenu: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            attachTile("photo.on.rectangle.angled", [0x3654D6, 0x2A47C9], "Фото", "до 10 сразу") { photoPicker = true }
            attachTile("video.fill", [0x7B7FF0, 0x5B3DF5], "Видео", "до минуты, покажите товар в деле") { videoPicker = true }
            attachTile("doc.fill", [0x5BA7E6, 0x2D78C4], "Файл", "PDF, Word, Excel, ZIP до 10 МБ") { fileImporter = true }
            if chat.canOffer { attachTile("tag.fill", [0xF6C453, 0xE08A1E], "Своя цена", "продавец ответит в чате") { offerSheet = true } }
        }
        .padding(10)
        .frame(width: 300)
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(T.line))
        .shadow(color: .black.opacity(0.18), radius: 25, y: 16)
    }

    func attachTile(_ icon: String, _ colors: [UInt32], _ title: String, _ hint: String, _ action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.spring(duration: 0.2)) { attachOpen = false }
            action()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)))
                Text(title).font(.on(15, .bold)).foregroundStyle(T.text)
                Text(hint).font(.on(12)).foregroundStyle(T.muted).lineSpacing(1).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.sunken))
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Подсказка в поле: на чистом листе поддержки — что написать.
    var prompt: String { if case .ask = kind, chat.askID == nil { return "Напишите, что случилось" } else { return "Сообщение" } }

    var canSend: Bool { !chat.sending && chat.pending == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Отправить: новое — сразу в ленту (ChatModel.enqueue), правка — после ответа сервера.
    func send() {
        let t = text
        if chat.editing != nil { Task { if await chat.saveEdit(t) { text = "" } } }
        else if chat.enqueue(t) { text = "" }
    }

    func startEdit(_ m: Message) {
        chat.replyTo = nil
        chat.editing = m
        text = m.body ?? ""
        focused = true
    }
}
