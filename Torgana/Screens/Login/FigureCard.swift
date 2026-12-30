import SwiftUI

// Карточка входа с фигурой: вид (26.12, макет «Торгана: вид в приложении»). Ход событий — FigureModel.swift.
// Места — как на сайте (.ac-* в app.css): фигура, заголовок, строка, поле, подсказка и кнопка; высота меняется плавно.
struct FigureCard: View {
    @ObservedObject var card: FigureModel
    /// Подписи переключателя «Вход / Регистрация» и шаги, с которых они начинаются.
    var seg: [(String, String)] = []
    /// Курсор в поле сразу (окно поверх настроек).
    var grab = false
    var openDoc: (String) -> Void = { _ in }
    @State private var shown = false

    private static let pad: CGFloat = 22

    private var segOn: Bool { card.step.seg != nil && !card.focused && !card.over }
    private var low: CGFloat { card.step.consent ? 32 : card.step.help ? 50 : card.step.low }
    private var asks: Bool { card.step.consent && !card.over }
    private var height: CGFloat { 428 + low + (asks ? 26 : 0) + (segOn ? 50 : 0) - (card.over && !card.stuck ? 60 : 0) }

    var body: some View {
        ZStack(alignment: .top) {
            halo(FigFX.green, card.haloOk)
            halo(FigFX.crimson, card.haloNo)
            RoundedRectangle(cornerRadius: 38, style: .continuous).fill(FigFX.plate).overlay(RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(T.edge, lineWidth: 1))
            if let at = card.burstAt { FigureBurst(start: at).offset(y: -157 + (segOn ? 50 : 0)).id(at) }
            if !seg.isEmpty { switcher }
            bars
            content.offset(y: segOn ? 50 : 0)
        }
        .frame(maxWidth: .infinity).frame(height: height, alignment: .top)
        .animation(.spring(response: 0.52, dampingFraction: 1), value: segOn)
        .animation(.spring(response: 0.52, dampingFraction: 1).delay(card.step.consent ? 0 : 0.1), value: low)   // согласие сначала гаснет, потом кнопка встаёт на его место
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .onChange(of: card.turn) { _, _ in shown = false }
        .onChange(of: card.value) { _, v in
            card.typed()
            guard card.step.kind == .code, v.count == 6, !card.busy else { return }
            let turn = card.turn
            Task { try? await Task.sleep(for: .milliseconds(420)); if card.turn == turn, card.value.count == 6 { await card.advance() } }
        }
    }

    private func halo(_ c: Color, _ o: Double) -> some View {
        RoundedRectangle(cornerRadius: 38, style: .continuous).fill(c.opacity(0.4)).padding(-2).blur(radius: 14).opacity(o).allowsHitTesting(false)
    }

    private var content: some View {
        ZStack(alignment: .top) {
            figure
            title.padding(.top, 146)
            under.padding(.top, 182)
            if card.pill { done.padding(.top, 228).transition(.opacity) }
            row.padding(.top, 228)
            note.padding(.top, 301)
            if card.step.help && !card.over { CodeHelp(step: card.step) { card.focused = false }.padding(.top, 325).transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.26).delay(0.3)), removal: .opacity.animation(.easeOut(duration: 0.12)))) }
            if asks {
                consent.padding(.top, 331).transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.26).delay(0.3)), removal: .opacity.animation(.easeOut(duration: 0.12))))
                terms.padding(.top, 336 + low + 64).transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.26).delay(0.3)), removal: .opacity.animation(.easeOut(duration: 0.12))))
            }
            button.padding(.top, 336 + low)
        }
    }

    // MARK: - Фигура

    private var figure: some View {
        ZStack(alignment: .top) {
            Ellipse().fill(card.tint == .green ? FigFX.green.opacity(0.52) : card.tint == .red ? FigFX.crimson.opacity(0.52) : Color(hex: 0x2A47C9, alpha: 0.5))
                .frame(width: 62, height: 15).blur(radius: 8).padding(.top, 115)
            ZStack {
                FigureView(fig: card.step.fig, tint: card.tint, open: card.open, glyph: card.glyph, check: card.check, cross: card.cross, mark: card.mark, sheen: card.sheen)
                    .id(card.step.fig)
                    .transition(.asymmetric(insertion: .fig(FigFade(scale: 0.5, turn: -10, opacity: 0)), removal: .fig(FigFade(blur: 3, scale: 0.5, turn: 10, opacity: 0))))
            }
            .modifier(FigKick(t: card.wobble, keys: [(0, 0), (0.16, -7), (0.33, 6), (0.5, -4), (0.66, 2.5), (0.83, -1), (1, 0)], how: .turn, anchor: UnitPoint(x: 0.5, y: 0.6)))
            .animation(.linear(duration: 0.62), value: card.wobble)
            .modifier(FigKick(t: card.bump, keys: [(0, 1), (0.5, 1.05), (1, 1)], how: .zoom, anchor: .bottom))
            .animation(.linear(duration: 0.46), value: card.bump)
            .modifier(FigKick(t: card.cheer, keys: [(0, 1), (0.3, 1.14), (0.68, 0.965), (1, 1)], how: .zoom, anchor: .bottom))
            .animation(.linear(duration: 0.78), value: card.cheer)
            .scaleEffect(0.84, anchor: .bottom).padding(.top, 27)
        }
        .accessibilityHidden(true)
    }

    private var bars: some View {
        let (n, all) = card.step.dots
        return HStack(spacing: 6) {
            ForEach(0..<all, id: \.self) { i in
                Capsule().fill(T.line).overlay(alignment: .leading) { Capsule().fill(T.accent).frame(width: i < n ? 24 : 0) }.frame(width: 24, height: 4).clipShape(Capsule())
            }
        }
        .padding(.top, 15).opacity(segOn || card.over ? 0 : 1)
        .animation(.easeOut(duration: 0.13).delay(segOn ? 0 : 0.13), value: segOn)   // полоски и переключатель не накладываются
        .accessibilityElement(children: .ignore).accessibilityLabel("Шаг \(n) из \(all)").accessibilityHidden(all == 0)
    }

    private var switcher: some View {
        let on = card.step.seg ?? 0
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raisedSm).frame(width: 109, height: 34).offset(x: on == 1 ? 109 : 0)
                .animation(FigureModel.soft, value: on)
            HStack(spacing: 0) {
                ForEach(seg.indices, id: \.self) { i in
                    Button { card.pick(seg[i].1) } label: {
                        Text(seg[i].0).font(.on(14, .bold)).foregroundStyle(i == on ? T.text : T.faint).frame(width: 109, height: 34).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).accessibilityAddTraits(i == on ? .isSelected : [])
                }
            }
        }
        .padding(4).background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(FigFX.well).overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(FigFX.rim, lineWidth: 1)))
        .padding(.top, 17).opacity(segOn ? 1 : 0).animation(.easeOut(duration: 0.13).delay(segOn ? 0.13 : 0), value: segOn).allowsHitTesting(segOn).accessibilityHidden(!segOn)
    }

    // MARK: - Тексты

    private var title: some View {
        ZStack {
            Text(card.title).font(.on(25, .heavy)).kerning(-0.75).foregroundStyle(T.text).lineLimit(1).minimumScaleFactor(0.8)
                .id(card.title).transition(.figText(card.dir))
        }
        .frame(maxWidth: .infinity).frame(height: 31).padding(.horizontal, 16)
        .accessibilityAddTraits(.isHeader)
    }

    private var under: some View {
        ZStack(alignment: .top) {
            HStack(spacing: 6) {
                Text(card.sub).font(.on(14.5, .medium)).foregroundStyle(T.muted).lineLimit(card.change ? 1 : 2).truncationMode(.middle).multilineTextAlignment(.center)
                if card.change {
                    Button("Изменить") { _ = card.back() }.font(.on(14.5, .semibold)).foregroundStyle(T.accent).fixedSize()
                        .buttonStyle(.plain).contentShape(Rectangle().inset(by: -12))
                }
            }
            .id(card.sub + (card.change ? "·" : "")).transition(.figText(card.dir))
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 16)
    }

    private var note: some View {
        ZStack(alignment: .top) {
            Group {
                switch card.note {
                case .none: Color.clear.frame(height: 1)
                case .text(let t): Text(t).foregroundStyle(T.muted)
                case .link(let t, let l): HStack(spacing: 5) { if !t.isEmpty { Text(t).foregroundStyle(T.muted) }; link(l, T.accent) }
                case .error(let t, let l):
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.circle").font(.system(size: 14, weight: .semibold))
                        Text(t).font(.on(13.5, .semibold)).lineLimit(2).minimumScaleFactor(0.85)
                        if let l { link(l, T.danger, underline: true) }
                    }
                    .foregroundStyle(T.danger)
                case .safe(let t):
                    HStack(spacing: 6) { Image(systemName: "checkmark.shield").font(.system(size: 14, weight: .semibold)).foregroundStyle(FigFX.green); Text(t).foregroundStyle(T.muted) }
                case .rules: rules
                case .resend: resend
                }
            }
            .font(.on(13.5)).id("\(card.note)").transition(.figNote(card.dir))
        }
        .frame(maxWidth: .infinity).padding(.horizontal, 16)
    }

    private func link(_ t: String, _ c: Color, underline: Bool = false) -> some View {
        Button { if card.stuck { Task { await card.finish() } } else { card.step.link?() } } label: {
            Text(t).font(.on(13.5, .semibold)).foregroundStyle(c).underline(underline).fixedSize().contentShape(Rectangle().inset(by: -13))
        }
        .buttonStyle(.plain)
    }

    private var rules: some View {
        HStack(spacing: 11) {
            ForEach(FigRules.all.indices, id: \.self) { i in
                let on = FigRules.all[i].1(card.value)
                HStack(spacing: 4) {
                    ZStack {
                        Circle().strokeBorder(on ? FigFX.green : T.muted, lineWidth: 1.3).background(Circle().fill(on ? FigFX.green : .clear))
                        AuthCheck().trim(from: 0, to: on ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)).padding(2.5)
                    }
                    .frame(width: 14, height: 14)
                    Text(FigRules.all[i].0).font(.on(13)).foregroundStyle(on ? FigFX.okInk : T.muted).lineLimit(1).fixedSize()
                }
                .animation(.easeOut(duration: 0.25), value: on)
                .accessibilityElement(children: .combine).accessibilityValue(on ? "есть" : "нет")
            }
        }
        .minimumScaleFactor(0.85)
    }

    /// «Не пришёл код? Повтор через 0:59» → «Отправить ещё раз».
    private var resend: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            let left = Int(card.until.timeIntervalSince(c.date).rounded(.up))
            HStack(spacing: 5) {
                Text("Не пришёл код?").foregroundStyle(T.muted)
                if left > 0 { Text(String(format: "Повтор через %d:%02d", left / 60, left % 60)).font(.on(13.5, .semibold)).monospacedDigit().foregroundStyle(T.muted) } else {
                    Button { Task { await card.resend() } } label: { Text("Отправить ещё раз").font(.on(13.5, .semibold)).foregroundStyle(T.accent).contentShape(Rectangle().inset(by: -13)) }.buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Поле

    /// Играет ответ сервера: вместо поля — рисованные буквы.
    private var play: Bool { card.phase == .ok || card.phase == .bad }

    private var row: some View {
        ZStack {
            FigureRow(step: card.step, value: card.value, focused: card.focused, play: play, shown: shown, wave: card.wave, red: card.red,
                      gather: card.gather, busy: card.busy, hop: card.hop)
                .id(card.turn)
                .transition(.asymmetric(insertion: .fig(FigFade(y: 24 * card.dir, scale: 0.96, opacity: 0)), removal: .fig(FigFade(y: -30 * card.dir, blur: 4, scale: 0.88, opacity: 0))))
                .accessibilityHidden(true)
            FigureRipples(run: card.ripple)
            if !card.step.user.isEmpty {
                // «Связке ключей» нужна почта рядом с паролем — тогда она предложит сохранить и подставить его.
                TextField("", text: .constant(card.step.user)).textContentType(.username).foregroundStyle(.clear).frame(width: 1, height: 1).clipped().opacity(0.01).allowsHitTesting(false).accessibilityHidden(true)
            }
            if let side = card.step.side {
                // Выбрали аккаунт из «Связки ключей» на шаге почты — она заполняет и пароль; он подставится на следующем шаге.
                SecureField("", text: Binding(get: { "" }, set: { if !$0.isEmpty { side($0) } })).textContentType(.password).foregroundStyle(.clear)
                    .frame(width: 1, height: 1).clipped().opacity(0.01).accessibilityHidden(true)
            }
            if !card.over {
                FigureInput(step: card.step, value: $card.value, focused: $card.focused, shown: shown, locked: card.busy, play: play, resign: card.over, grab: grab || card.turn > 0) { Task { await card.advance() } }
                    .frame(height: 58)
                    .id(card.turn)
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
                if card.step.kind == .password { eye }
            }
        }
        .frame(height: 58)
        .modifier(FigKick(t: card.shake, keys: [(0, 0), (0.14, -10), (0.28, 9), (0.43, -7), (0.57, 5), (0.71, -3), (0.86, 1.5), (1, 0)], how: .slide))
        .animation(.linear(duration: 0.56), value: card.shake)
        .padding(.horizontal, Self.pad)
    }

    private var eye: some View {
        Button { shown.toggle(); Haptic.select() } label: {
            Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 17)).foregroundStyle(T.faint).contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).opacity(card.wave ? 0 : 1).padding(.trailing, 6).frame(maxWidth: .infinity, alignment: .trailing)
        .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
    }

    private var done: some View {
        HStack(spacing: 10) {
            FigurePop()
            Text(card.ended?.pill ?? "").font(.on(16, .semibold)).foregroundStyle(FigFX.okInk).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).frame(height: 58)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(FigFX.okBg).overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(FigFX.okLine, lineWidth: 1)))
        .padding(.horizontal, Self.pad)
    }

    /// Согласие на обработку данных — галочкой, соглашение и правила — строкой под кнопкой (30.12), как на сайте.
    /// Квадратик — отдельная кнопка: нажатие по ссылке открывает документ, а не ставит галочку.
    private var consent: some View {
        HStack(spacing: 11) {
            Button { card.agreed.toggle(); Haptic.tap() } label: {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(card.agreed ? AnyShapeStyle(T.accentFill) : AnyShapeStyle(FigFX.well))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(T.muted.opacity(card.agreed ? 0 : 0.85), lineWidth: 1.3))
                    .overlay { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white).scaleEffect(card.agreed ? 1 : 0.3).opacity(card.agreed ? 1 : 0) }
                    .frame(width: 24, height: 24).frame(width: 44, height: 44).contentShape(Rectangle()).padding(-10)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: card.agreed)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Согласие на обработку моих данных")
            .accessibilityValue(card.agreed ? "отмечено" : "не отмечено")
            .accessibilityIdentifier("auth-consent")
            Text("Согласие на [обработку моих данных](torgana-doc://consent)").lineLimit(1).minimumScaleFactor(0.8).modifier(docText)
            Spacer(minLength: 0)
        }
        .frame(height: 24)
        .modifier(FigKick(t: card.nudge, keys: [(0, 0), (0.2, -6), (0.4, 5), (0.6, -3), (0.8, 2), (1, 0)], how: .slide))
        .animation(.linear(duration: 0.38), value: card.nudge)
        .padding(.leading, 24).padding(.trailing, Self.pad)
    }

    private var terms: some View {
        Text("Создавая аккаунт, вы принимаете\n[соглашение](torgana-doc://terms) и [правила](torgana-doc://rules)")
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).modifier(docText)
            .frame(maxWidth: .infinity).frame(height: 34).padding(.horizontal, Self.pad)
    }

    private var docText: DocText { DocText(open: openDoc) }
    private struct DocText: ViewModifier {
        let open: (String) -> Void
        func body(content: Content) -> some View {
            content.font(.on(12.5, .medium)).foregroundStyle(T.muted).tint(T.accent)
                .environment(\.openURL, OpenURLAction { url in open(url.host ?? ""); return .handled })
        }
    }

    // MARK: - Кнопка

    private var button: some View {
        GeometryReader { g in
            Button { Task { await card.advance() } } label: {
                ZStack {
                    Capsule().fill(FigFX.pale)
                    Capsule().fill(T.accentFill).opacity(card.phase == .busy || (card.phase == .idle && card.ready) ? 1 : 0)
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0x45D176), Color(hex: 0x27BB58), Color(hex: 0x1FA34A)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: FigFX.green.opacity(0.34), radius: 9, y: 9).opacity(card.phase == .ok ? 1 : 0)
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0xEE5059), Color(hex: 0xDC3540), Color(hex: 0xC32934)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: FigFX.crimson.opacity(0.3), radius: 9, y: 9).opacity(card.phase == .bad ? 1 : 0)
                    Text(card.step.cta).font(.on(16, .semibold)).foregroundStyle(.white).fixedSize().frame(width: 1)   // ширина 1: длинная подпись не мешает сжаться в круг
                        .animation(.easeOut(duration: 0.13).delay(card.narrow ? 0 : 0.2)) { $0.opacity(card.narrow ? 0 : 1) }   // гаснет раньше, чем кнопка станет кругом
                        .id(card.step.cta).transition(.figText(card.dir))
                    // Отдельная группа: у галочки и дуги своя скорость, но место они меняют вместе с кнопкой — иначе выезжали из круга.
                    ZStack {
                        if card.phase == .busy || card.phase == .ok {
                            FigureSpinner(full: card.phase == .ok).opacity(card.narrow && !card.signed ? 1 : 0)
                                .animation(.easeOut(duration: 0.13).delay(card.signed ? 0.3 : 0), value: card.signed).transition(.opacity)
                        }
                        // верно: дуга замкнулась в кольцо, кольцо сменяет галочка
                        AuthCheck().trim(from: 0, to: card.signed ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)).frame(width: 24, height: 24)
                            .opacity(card.signed ? 1 : 0)
                            .animation(card.signed ? .timingCurve(0.3, 0.7, 0.3, 1, duration: 0.26).delay(0.34) : .easeOut(duration: 0.1), value: card.signed)
                    }
                    .frame(width: 52, height: 52).geometryGroup()
                    Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                        .opacity(card.phase == .bad ? 1 : 0).scaleEffect(card.phase == .bad ? 1 : 0.5).rotationEffect(.degrees(card.phase == .bad ? 0 : -90))
                }
                .frame(width: card.narrow ? 52 : g.size.width, height: 52)
                .contentShape(Capsule())
            }
            .buttonStyle(FigurePress())
            .frame(width: g.size.width)
            .animation(.easeInOut(duration: 0.18), value: card.ready)
        }
        .frame(height: 52).padding(.horizontal, Self.pad)
        .opacity(card.over ? 0 : 1).scaleEffect(card.over ? 0.4 : 1)
        .allowsHitTesting(!card.busy && !card.over)
        .accessibilityHidden(card.over)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(card.busy ? card.step.busy : card.step.cta)
        .accessibilityIdentifier("auth-go")
        .accessibilityAction { Task { await card.advance() } }
    }
}

struct FigurePress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
