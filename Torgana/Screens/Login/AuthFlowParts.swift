import SwiftUI

// Вход и регистрация 2.2 (23.12, по видео владельца «The Softest Login UI», в палитре Торганы; на сайте — позже).
// Части экрана LoginView: кольцо вокруг знака, круглая кнопка «дальше», точки шагов, переключатель «Вход / Регистрация»,
// переключатель темы, поле шага и клетки кода. Оранжевая полоса — T.orange.

/// Кольцо вокруг знака. Оранжевая дуга крутится всё время; успех (doneAt) — плавно замедляется и дорастает
/// до полного круга, в центре вместо знака рисуется галочка; ошибка (errorAt) — дуга на миг краснеет.
struct AuthRing: View {
    var doneAt: Date?
    var errorAt: Date?
    private static let start = Date()
    private static let speed = 2 * Double.pi / 1.5   // оборот за полторы секунды
    private static let settle = 0.9                  // замедление до остановки
    /// UI-тест (-calmRing YES): кольцо стоит — иначе XCUITest не успевает снять дерево экрана, который всё время перерисовывается.
    #if DEBUG
    private static let calm = UserDefaults.standard.bool(forKey: "calmRing")
    #else
    private static let calm = false
    #endif

    var body: some View {
        ZStack {
            Circle().fill(T.sunken)
            TimelineView(.animation(minimumInterval: nil, paused: Self.calm)) { ctx in
                let s = Self.arc(at: ctx.date, doneAt: doneAt)
                let red = errorAt.map { max(0, 1 - ctx.date.timeIntervalSince($0) / 0.7) } ?? 0
                Canvas { g, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    var p = Path()
                    if s.length > 0.995 { p.addEllipse(in: CGRect(x: 4.5, y: 4.5, width: size.width - 9, height: size.height - 9)) } else {
                        p.addArc(center: c, radius: size.width / 2 - 4.5, startAngle: .radians(s.angle),
                                 endAngle: .radians(s.angle + s.length * 2 * .pi), clockwise: false)
                    }
                    let st = StrokeStyle(lineWidth: 4.5, lineCap: .round)
                    g.stroke(p, with: .color(T.orange), style: st)
                    if red > 0 { g.stroke(p, with: .color(T.hot.opacity(red)), style: st) }
                }
            }
            Circle().fill(T.raised).padding(16)
            ZStack {
                BrandMark(width: 50).opacity(doneAt == nil ? 1 : 0).scaleEffect(doneAt == nil ? 1 : 0.6)
                AuthCheck().trim(from: 0, to: doneAt == nil ? 0 : 1)
                    .stroke(T.orange, style: StrokeStyle(lineWidth: 3.2, lineCap: .round, lineJoin: .round))
                    .frame(width: 44, height: 44)
                    .scaleEffect(doneAt == nil ? 0.3 : 1).rotationEffect(.degrees(doneAt == nil ? -25 : 0))
                    .opacity(doneAt == nil ? 0 : 1)
            }
            .animation(.spring(response: 0.55, dampingFraction: 0.62), value: doneAt)
        }
        .frame(width: 148, height: 148)
        .accessibilityHidden(true)
    }

    /// Угол начала дуги и её длина (доля круга). До успеха — равномерно; после — скорость падает до нуля за settle секунд.
    static func arc(at now: Date, doneAt: Date?) -> (angle: Double, length: Double) {
        let base = -Double.pi / 2
        guard let doneAt else { return (base + speed * now.timeIntervalSince(start), 0.25) }
        let td = doneAt.timeIntervalSince(start)
        let u = min(1, max(0, now.timeIntervalSince(doneAt) / settle))
        let eased = 1 - pow(1 - u, 3)
        return (base + speed * td + speed * settle * (u - u * u / 2), 0.25 + 0.75 * eased)
    }
}

/// Галочка в центре кольца — рисуется линией.
struct AuthCheck: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let s = r.width / 24
        p.move(to: CGPoint(x: r.minX + 5 * s, y: r.minY + 12.5 * s))
        p.addLine(to: CGPoint(x: r.minX + 9.5 * s, y: r.minY + 17 * s))
        p.addLine(to: CGPoint(x: r.minX + 19 * s, y: r.minY + 7.5 * s))
        return p
    }
}

/// Круглая кнопка «дальше»; пока ждём сервер — вокруг крутится оранжевая дуга, стрелка прячется.
struct AuthGoButton: View {
    var busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.right").font(.system(size: 21, weight: .bold)).foregroundStyle(T.text)
                .opacity(busy ? 0 : 1).scaleEffect(busy ? 0.6 : 1)
                .frame(width: 74, height: 74)
                .background(Circle().fill(T.raised))
                .overlay {
                    if busy {
                        TimelineView(.animation) { ctx in
                            let a = ctx.date.timeIntervalSinceReferenceDate * 2 * .pi / 0.8
                            Canvas { g, size in
                                var p = Path()
                                p.addArc(center: CGPoint(x: size.width / 2, y: size.height / 2), radius: size.width / 2 - 3.5,
                                         startAngle: .radians(a), endAngle: .radians(a + .pi * 0.55), clockwise: false)
                                g.stroke(p, with: .color(T.orange), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                            }
                        }
                        .frame(width: 88, height: 88)
                        .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: 0.25), value: busy)
        }
        .buttonStyle(AuthPressStyle())
        .accessibilityLabel(busy ? "Проверяем" : "Дальше")
        .accessibilityIdentifier("auth-go")
    }
}

/// Нажатие — кнопка мягко вдавливается.
struct AuthPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

/// Точки шагов: текущая вытягивается в оранжевую полоску, пройденные — бледно-оранжевые.
struct AuthDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i <= current ? T.orange : T.surface2)
                    .opacity(i < current ? 0.45 : 1)
                    .frame(width: i == current ? 22 : 6, height: 6)
            }
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: current)
        .animation(.easeOut(duration: 0.3), value: count)
        .accessibilityHidden(true)
    }
}

/// «Вход / Регистрация»: белая плашка переезжает с пружинкой.
struct AuthSeg: View {
    let register: Bool
    let pick: (Bool) -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raisedSm)
                .frame(width: 109, height: 34)
                .offset(x: register ? 109 : 0)
            HStack(spacing: 0) {
                seg("Вход", on: !register) { pick(false) }
                seg("Регистрация", on: register) { pick(true) }
            }
        }
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.sunken))
        .animation(.spring(response: 0.5, dampingFraction: 0.72), value: register)
    }

    private func seg(_ t: String, on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            Text(t).font(.on(14, .bold)).foregroundStyle(on ? T.text : T.faint).frame(width: 109, height: 34).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Тема прямо на экране входа (как на видео): солнце / луна. Меняется плавно — окна перекрашиваются растворением.
struct AuthThemePill: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 4) {
            item("sun.max", .light)
            item("moon", .dark)
        }
        .padding(4)
        .background(Capsule().fill(T.sunken))
    }

    private func item(_ icon: String, _ s: ColorScheme) -> some View {
        Button {
            guard scheme != s else { return }
            Haptic.select()
            UserDefaults.standard.set(s == .dark ? "dark" : "light", forKey: "theme")
            let style: UIUserInterfaceStyle = s == .dark ? .dark : .light
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                for w in scene.windows { UIView.transition(with: w, duration: 0.4, options: .transitionCrossDissolve) { w.overrideUserInterfaceStyle = style } }
            }
        } label: {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(scheme == s ? T.text : T.faint)
                .frame(width: 34, height: 30)
                .background { if scheme == s { Capsule().fill(T.raisedSm) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(s == .dark ? "Тёмная тема" : "Светлая тема")
    }
}

/// Поле шага: значок, подпись над вводом; у пароля — «глазок».
struct AuthStepField: View {
    let icon: String
    let label: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    var secure = false
    var focus: FocusState<Bool>.Binding
    var id = ""
    let submit: () -> Void
    @State private var shown = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 17)).foregroundStyle(T.faint).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(label).font(.on(11.5, .bold)).foregroundStyle(T.faint)
                Group {
                    if secure && !shown { SecureField(placeholder, text: $text) } else { TextField(placeholder, text: $text) }
                }
                .focused(focus)
                .accessibilityIdentifier(id)
                .keyboardType(keyboard)
                .textContentType(content)
                .textInputAutocapitalization(keyboard == .emailAddress || secure ? .never : .words)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .onSubmit(submit)
                .font(.on(16.5, .semibold)).foregroundStyle(T.text).tint(T.orange)
            }
            if secure {
                Button { shown.toggle() } label: {
                    Image(systemName: shown ? "eye.slash" : "eye").font(.system(size: 16)).foregroundStyle(T.faint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(shown ? "Скрыть пароль" : "Показать пароль")
            }
        }
        .padding(.horizontal, 18).frame(height: 62)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = true }
    }
}

/// Код из письма: шесть клеток, ввод — скрытым полем (подставляется из письма, .oneTimeCode).
struct AuthCodeBoxes: View {
    @Binding var code: String
    var focus: FocusState<Bool>.Binding

    var body: some View {
        ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad).textContentType(.oneTimeCode)
                .focused(focus)
                .accessibilityIdentifier("auth-code")
                .frame(width: 1, height: 1).opacity(0.01)
                .onChange(of: code) { _, v in
                    let d = String(v.filter(\.isNumber).prefix(6))
                    if d != v { code = d }
                }
            HStack(spacing: 8) {
                ForEach(0..<6, id: \.self) { i in
                    let ch = i < code.count ? String(Array(code)[i]) : ""
                    ZStack {
                        if !ch.isEmpty { Text(ch).font(.on(24, .heavy)).foregroundStyle(T.text).transition(.scale(scale: 0.4).combined(with: .opacity)) }
                    }
                        .frame(width: 44, height: 58)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(T.orange, lineWidth: i == code.count && focus.wrappedValue ? 2 : 0))
                        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: ch)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { focus.wrappedValue = true }
        }
        .frame(height: 62)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Код из письма: \(code.count) из 6 цифр")
    }
}

/// Тряска поля при ошибке.
struct AuthShake: GeometryEffect {
    var travel: CGFloat
    var animatableData: CGFloat {
        get { travel }
        set { travel = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(travel * .pi * 4) * (1 - travel.truncatingRemainder(dividingBy: 1)), y: 0))
    }
}

/// Поле уезжает и приезжает сбоку с лёгким уменьшением (направление — dir: вперёд или назад).
struct AuthSlide: ViewModifier {
    let x: CGFloat
    let on: Bool
    func body(content: Content) -> some View {
        content.offset(x: on ? x : 0).scaleEffect(on ? 0.96 : 1).opacity(on ? 0 : 1)
    }
}
