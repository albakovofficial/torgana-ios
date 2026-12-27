import SwiftUI
import UIKit

// Поле карточки входа — обычное поле iPhone: буквы, курсор, выделение и «Вставить» системные, появляются сразу (28.12, владелец).
// Рисованные буквы (FigureRow) видны только в ответ: верно — зеленеют и подпрыгивают, не подошло — стираются (play).
// Код из письма — шесть клеток: поле под ними прозрачное, цифры встают сразу.

enum FigFX {
    /// Проверки CI (-calmRing YES): ничего не мигает — иначе XCUITest не успевает снять дерево экрана.
    #if DEBUG
    static let calm = UserDefaults.standard.bool(forKey: "calmRing")
    #else
    static let calm = false
    #endif
    static let okBg = Color.dyn(0xE2F4E7, 0x17382A)
    static let okInk = Color.dyn(0x176A35, 0x7BE3A0)
    static let okLine = Color.dyn(0x2FB65C, 0x37B566)
    static let noBg = Color.dyn(0xFBE9E6, 0x43202A)
    static let noLine = Color.dyn(0xD5404A, 0xD94C56)
    static let pale = Color.dyn(0xA9B7EE, 0x39446F)
    static let green = Color(hex: 0x27B45F)
    static let crimson = Color(hex: 0xDC3540)
    /// Карточка и поля входа: края чёткие и в тёмной теме — светлая половина мягкой тени их размывала (26.12).
    static var plate: some ShapeStyle { T.card.shadow(.drop(color: T.shDark, radius: 12, x: 0, y: 8)) }
    static var well: some ShapeStyle { T.surface.shadow(.inner(color: T.shDark, radius: 3, x: 0, y: 2)) }
    static let rim = Color.dyn(0xE4E6EA, 0x40434C)
    /// Почта не помещается — буквы мельче, чтобы адрес был виден целиком: по нему придёт код.
    static func size(_ text: String, _ kind: FigStep.Kind, width: CGFloat) -> CGFloat {
        guard kind == .email, width > 0 else { return 17 }
        let w = (text as NSString).size(withAttributes: [.font: font(17)]).width + 4
        return w > width ? max(12.5, (17 * width / w * 2).rounded(.down) / 2) : 17
    }
    static func font(_ size: CGFloat) -> UIFont { UIFont(name: "Onest-Medium", size: size) ?? .systemFont(ofSize: size, weight: .medium) }
    static let okGrad = LinearGradient(colors: [Color(hex: 0x3FCF70), Color(hex: 0x1FA84D)], startPoint: .top, endPoint: .bottom)
}

/// Появление и уход: сдвиг, размытие, уменьшение.
struct FigFade: ViewModifier {
    var x: CGFloat = 0
    var y: CGFloat = 0
    var blur: CGFloat = 0
    var scale: CGFloat = 1
    var turn: Double = 0
    var opacity: Double = 1
    func body(content: Content) -> some View {
        content.scaleEffect(scale).rotationEffect(.degrees(turn)).offset(x: x, y: y).blur(radius: blur).opacity(opacity)
    }
}

@MainActor
extension AnyTransition {
    static func fig(_ a: FigFade) -> AnyTransition { .modifier(active: a, identity: FigFade()) }
    /// Смена строки: старая уходит вверх и размывается, новая поднимается снизу.
    static func figText(_ dir: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .fig(FigFade(y: 9 * dir, blur: 7, opacity: 0)), removal: .fig(FigFade(y: -9 * dir, blur: 7, opacity: 0)))
    }
    /// Строка под полем: новая ждёт, пока уйдёт прежняя и встанет поле, — не наезжают.
    static func figNote(_ dir: CGFloat) -> AnyTransition {
        .asymmetric(insertion: .fig(FigFade(y: 9 * dir, blur: 7, opacity: 0)).animation(.spring(response: 0.5, dampingFraction: 1).delay(0.18)),
                    removal: .fig(FigFade(y: -9 * dir, blur: 7, opacity: 0)).animation(.easeOut(duration: 0.18)))
    }
    /// Буква или цифра: встаёт сразу, уходит вниз (не подошло — по одной с конца).
    static func figLetter(_ delay: Double) -> AnyTransition {
        .asymmetric(insertion: .identity,
                    removal: .fig(FigFade(y: 13, blur: 4, scale: 0.7, opacity: 0)).animation(.easeIn(duration: 0.19).delay(delay)))
    }
}

/// Мигающий курсор.
struct FigCaret: View {
    let height: CGFloat
    var body: some View {
        TimelineView(.periodic(from: .now, by: FigFX.calm ? 3600 : 0.53)) { c in
            let on = FigFX.calm || Int(c.date.timeIntervalSinceReferenceDate / 0.53) % 2 == 0
            Capsule().fill(T.accent).frame(width: 2, height: height).opacity(on ? 1 : 0)
        }
    }
}

/// То, что видно на месте поля: подпись, буквы, рамка — или шесть клеток.
struct FigureRow: View {
    let step: FigStep
    let value: String
    let focused: Bool
    let play: Bool
    let shown: Bool
    let wave: Bool
    let red: Bool
    let gather: Bool
    let busy: Bool
    let hop: CGFloat

    static let hops: [(CGFloat, CGFloat)] = [(0, 0), (0.35, 1), (1, 0)]

    var body: some View {
        GeometryReader { g in
            if step.kind == .code { cells(g.size.width) } else { field(g.size.width) }
        }
        .frame(height: 58)
    }

    private var ink: Color { red ? T.danger : wave ? FigFX.okInk : T.text }
    private var lift: Bool { focused || !value.isEmpty }

    private func box(_ r: CGFloat) -> RoundedRectangle { RoundedRectangle(cornerRadius: r, style: .continuous) }

    @ViewBuilder private func plain(_ r: CGFloat) -> some View { box(r).fill(FigFX.well).overlay(box(r).strokeBorder(FigFX.rim, lineWidth: 1)) }
    private func tinted(_ r: CGFloat, _ fill: Color, _ line: Color, _ glow: Color) -> some View {
        box(r).fill(fill).overlay(box(r).strokeBorder(line, lineWidth: 1.3))
            .background(box(r + 3.5).fill(glow.opacity(0.28)).padding(-3.5))
            .shadow(color: glow.opacity(0.28), radius: 7, y: 6)
    }
    private func ring(_ r: CGFloat) -> some View {
        box(r + 1.5).strokeBorder(T.accent, lineWidth: 2)
            .background(box(r + 5.5).strokeBorder(T.accent.opacity(0.2), lineWidth: 4).padding(-4))
            .padding(-1.5)
    }

    /// Успех: буквы собираются к середине. Не подошло: стираются с конца, по одной.
    private func inward(_ i: Int, _ w: CGFloat, _ dots: Bool) -> CGFloat {
        let step: CGFloat = dots ? 14 : 9.5
        return (w / 2 - 18 - (CGFloat(i) + 0.5) * step) * 0.85
    }
    private func leave(_ i: Int, _ n: Int) -> Double { Double(n - 1 - i) * min(0.045, 0.4 / Double(max(1, n))) }

    private func field(_ w: CGFloat) -> some View {
        let dots = step.kind == .password && !shown
        let chars = Array(value), room = max(0, w - 70), size = FigFX.size(value, step.kind, width: room)
        let wide = !dots && (value as NSString).size(withAttributes: [.font: FigFX.font(size)]).width > room
        return ZStack(alignment: .topLeading) {
            plain(18)
            tinted(18, FigFX.okBg, FigFX.okLine, FigFX.green)
                .mask(alignment: .leading) { Rectangle().padding(-24).scaleEffect(x: wave ? 1 : 0, anchor: .leading) }
            tinted(18, FigFX.noBg, FigFX.noLine, FigFX.crimson).opacity(red ? 1 : 0)
            ring(18).opacity(focused && !busy ? 1 : 0).scaleEffect(focused && !busy ? 1 : 0.985).animation(.easeOut(duration: 0.18), value: focused && !busy)
            Text(step.label).font(.on(16)).foregroundStyle(T.faint).lineLimit(1)
                .scaleEffect(lift ? 0.76 : 1, anchor: .topLeading).offset(x: 18, y: lift ? 8 : 18)
                .animation(FigureModel.soft, value: lift)
            HStack(spacing: 0) {
                ForEach(chars.indices, id: \.self) { i in
                    Group {
                        if dots { Circle().frame(width: 9, height: 9).frame(width: 14, height: 32) } else { Text(String(chars[i])).font(.on(size, .medium)).frame(height: 32).fixedSize() }
                    }
                    .foregroundStyle(ink)
                    .animation(.easeInOut(duration: 0.15).delay(Double(i) * (red ? 0.018 : 0.038)), value: wave || red)
                    .modifier(FigKick(t: hop, keys: Self.hops, how: .lift(0.25)))
                    .animation(.linear(duration: 0.4).delay(0.04 + Double(i) * 0.038), value: hop)
                    .offset(x: gather ? inward(i, w, dots) : 0).opacity(gather ? 0 : 1)
                    .id("\(i)\(dots)")
                    .transition(.figLetter(red ? leave(i, chars.count) : 0))
                }
            }
            .frame(width: room, height: 32, alignment: wide || CGFloat(chars.count) * 14 > room && dots ? .trailing : .leading)
            .mask { Rectangle().padding(.vertical, -16) }
            .animation(play ? FigureModel.pop : nil, value: value)
            .offset(x: 18, y: 22)
            .opacity(play ? 1 : 0).transaction(value: play) { $0.animation = nil }
            if step.kind == .text || step.kind == .email {
                let ok = step.valid(value)
                ZStack {
                    Circle().fill(FigFX.okGrad)
                    AuthCheck().trim(from: 0, to: ok ? 1 : 0).stroke(.white, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)).frame(width: 15, height: 15)
                        .animation(.easeInOut(duration: 0.22).delay(ok ? 0.13 : 0), value: ok)
                }
                .frame(width: 24, height: 24).scaleEffect(ok ? 1 : 0.2).opacity(ok ? 1 : 0)
                .animation(FigureModel.pop, value: ok)
                .offset(x: w - 40, y: 17)
            }
        }
        .frame(width: w, height: 58, alignment: .topLeading)
        .scaleEffect(x: gather ? 0.36 : 1, y: gather ? 0.86 : 1).opacity(gather ? 0 : 1)
    }

    private func cells(_ w: CGFloat) -> some View {
        let gap: CGFloat = 9, cw = (w - gap * 5) / 6, chars = Array(value), at = min(5, chars.count)
        return ZStack(alignment: .topLeading) {
            ForEach(0..<6, id: \.self) { i in
                let k = CGFloat(i) - 2.5
                ZStack {
                    plain(16)
                    tinted(16, FigFX.okBg, FigFX.okLine, FigFX.green).opacity(wave ? 1 : 0).animation(.easeInOut(duration: 0.17).delay(wave ? Double(i) * 0.066 : 0), value: wave)
                    tinted(16, FigFX.noBg, FigFX.noLine, FigFX.crimson).opacity(red ? 1 : 0).animation(.easeInOut(duration: 0.18).delay(Double(red ? i : 5 - i) * 0.04), value: red)
                    if i < chars.count {
                        Text(String(chars[i])).font(.on(22, .semibold)).foregroundStyle(ink)
                            .animation(.easeInOut(duration: 0.17).delay(Double(i) * 0.06), value: wave || red)
                            .id(chars[i]).transition(.figLetter(red ? Double(5 - i) * 0.055 : 0))
                    }
                }
                .frame(width: cw, height: 58)
                .modifier(FigKick(t: hop, keys: Self.hops, how: .lift(0.07)))
                .animation(.linear(duration: 0.43).delay(Double(i) * 0.066), value: hop)
                .offset(x: CGFloat(i) * (cw + gap) - (gather ? k * w * 0.153 : 0))
                .scaleEffect(gather ? 0.85 : 1).opacity(gather ? 0 : 1)
            }
            let on = focused && !busy && chars.count < 6
            ZStack { ring(16); FigCaret(height: 26) }
                .frame(width: cw, height: 58)
                .offset(x: CGFloat(at) * (cw + gap))
                .animation(FigureModel.soft, value: at)
                .opacity(on ? 1 : 0).animation(.easeInOut(duration: 0.16), value: on)
        }
        .frame(width: w, height: 58, alignment: .topLeading)
        .animation(red ? FigureModel.pop : nil, value: value)
    }
}

/// Поле ввода UIKit поверх FigureRow.
struct FigureInput: UIViewRepresentable {
    let step: FigStep
    @Binding var value: String
    @Binding var focused: Bool
    let shown: Bool
    let locked: Bool
    var play = false                  // вместо поля — рисованные буквы (ответ сервера)
    let resign: Bool
    let grab: Bool                    // встать в поле сразу (следующий шаг — клавиатура не прыгает)
    let submit: () -> Void

    final class Field: UITextField {
        var grab = false
        /// Поле, в котором сейчас курсор: шаги сменяются, и прежнее поле не должно снимать рамку с нового.
        weak static var active: Field?
        /// Текст поменял сам iPhone (автозаполнение, «Связка ключей») — без события о вводе.
        var filled: (() -> Void)?
        override var text: String? { didSet { if text != oldValue { filled?() } } }
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if grab, window != nil { grab = false; becomeFirstResponder() }
        }
    }

    /// Место поля внутри рамки: сверху — подпись, справа — галочка или глаз. Нажатие в любом месте рамки — в поле.
    final class Place: UIView {
        let field = Field()
        var whole = false             // код: поле во всю ширину под клетками
        override func layoutSubviews() {
            super.layoutSubviews()
            field.frame = whole ? bounds : CGRect(x: 18, y: 22, width: max(0, bounds.width - 70), height: 32)
            fit()
        }
        var kind = FigStep.Kind.text
        func fit() {
            let size = FigFX.size(field.text ?? "", kind, width: field.bounds.width)
            if field.font?.pointSize != size { field.font = FigFX.font(size) }
        }
        override func hitTest(_ p: CGPoint, with e: UIEvent?) -> UIView? {
            guard isUserInteractionEnabled, !isHidden, point(inside: p, with: e) else { return nil }
            return field.hitTest(convert(p, to: field), with: e) ?? field
        }
    }

    @MainActor final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: FigureInput
        var quiet = false             // меняем поле сами — не сообщать
        var known = ""                // значение, которое поле и модель уже согласовали
        init(_ p: FigureInput) { parent = p }

        @objc func changed(_ f: UITextField) {
            guard !quiet else { return }
            var t = f.text ?? ""
            switch parent.step.kind {
            case .code: t = String(t.filter { $0.isASCII && $0.isNumber }.prefix(6))
            case .email: t = String(t.filter { !$0.isWhitespace }.prefix(120))   // вставили с пробелом — не мешает
            case .text: t = String(t.prefix(120))
            case .password: break
            }
            if t != f.text { quiet = true; f.text = t; quiet = false }
            known = t
            if t != parent.value { parent.value = t }
            (f.superview as? Place)?.fit()
        }
        /// Поле заполнил iPhone: забираем текст, даже если события о вводе не было (или оно придёт позже).
        func pull(_ f: UITextField) {
            guard !quiet else { return }
            Task { @MainActor [weak f] in if let f, (f.text ?? "") != self.known { self.changed(f) } }
        }
        @objc func noticed(_ n: Notification) { if let f = n.object as? UITextField { pull(f) } }
        func textField(_ f: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool { !parent.locked }
        func textFieldDidBeginEditing(_ f: UITextField) {
            Field.active = f as? Field
            Task { @MainActor in self.parent.focused = true }
        }
        func textFieldDidEndEditing(_ f: UITextField) {
            pull(f)
            // Шаг сменился — курсор уже в следующем поле: рамка остаётся у него.
            Task { @MainActor [weak f] in
                try? await Task.sleep(for: .milliseconds(120))
                guard let f, f.window != nil, !f.isFirstResponder, Field.active === f else { return }
                self.parent.focused = false
            }
        }
        func textFieldShouldReturn(_ f: UITextField) -> Bool { parent.submit(); return false }
        func textFieldDidChangeSelection(_ f: UITextField) { pull(f) }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Place {
        let box = Place(), f = box.field
        box.kind = step.kind
        box.whole = step.kind == .code
        box.addSubview(f)
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
        f.font = FigFX.font(17)
        f.borderStyle = .none
        f.autocorrectionType = .no
        f.spellCheckingType = .no
        f.returnKeyType = .next
        f.textContentType = step.content
        f.keyboardType = step.kind == .code ? .numberPad : step.kind == .email ? .emailAddress : .default
        f.autocapitalizationType = step.kind == .text ? .words : .none
        f.isSecureTextEntry = step.kind == .password
        f.accessibilityIdentifier = step.access
        f.accessibilityLabel = step.kind == .code ? "Код из письма" : step.label
        f.text = value
        context.coordinator.known = value
        f.filled = { [weak f, weak c = context.coordinator] in if let f { c?.pull(f) } }
        NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Coordinator.noticed(_:)), name: UITextField.textDidChangeNotification, object: f)
        f.grab = grab
        look(f)
        return box
    }

    /// Буквы и курсор — системные; прозрачны у кода (его рисуют клетки) и пока играет ответ.
    private func look(_ f: Field) {
        let hidden = step.kind == .code || play
        f.textColor = hidden ? .clear : UIColor(T.text)
        f.tintColor = hidden || locked ? .clear : UIColor(T.accent)
    }

    func updateUIView(_ box: Place, context: Context) {
        let c = context.coordinator, f = box.field
        c.parent = self
        c.quiet = true
        // Значение сменила карточка (очистка, следующий шаг) — ставим его; иначе главнее то, что уже стоит в поле:
        // раньше перерисовка стирала пароль, который подставил iPhone.
        if value != c.known { c.known = value; f.text = value; box.fit() } else if (f.text ?? "") != value { c.quiet = false; c.pull(f); c.quiet = true }
        let secure = step.kind == .password && !shown
        if f.isSecureTextEntry != secure {
            f.isSecureTextEntry = secure
            // Иначе iPhone стирает весь пароль при первой же новой букве.
            if secure, f.isFirstResponder, let t = f.text, !t.isEmpty { f.text = ""; f.insertText(t) }
        }
        look(f)
        c.quiet = false
        if resign, f.isFirstResponder { f.resignFirstResponder() }
    }

    func sizeThatFits(_ p: ProposedViewSize, uiView: Place, context: Context) -> CGSize? { CGSize(width: p.width ?? 300, height: p.height ?? 58) }
}
