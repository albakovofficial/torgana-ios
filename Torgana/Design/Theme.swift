import SwiftUI
import UIKit

// Фирменный стиль Торганы — те же цвета, что у сайта (public/assets/app.css, :root и тёмная тема).
// Светлая и тёмная тема переключаются вместе с iPhone.
extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
    /// Цвет со своим значением в тёмной теме.
    static func dyn(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light, alpha: lightAlpha) })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

enum T {
    // Мягкий интерфейс (20.12, холст «Торгана в мягком стиле»). 21.12 (владелец): светлая тема — вариант Б, белые карточки
    // на светло-сером (#F5F6F8) и кобальт; тёмная — прежняя.
    // Всё сделано из одного тёплого материала: приподнятое — двумя тенями (тёмной снизу справа, светлой сверху слева),
    // вдавленное — внутренними тенями. Синий — глубокий кобальт без градиентов, коралловый — только акценты.
    static let bg = Color.dyn(0xF5F6F8, 0x1E1F23)
    static let card = Color.dyn(0xFFFFFF, 0x282A2F)   // 20.12 «чётко»: в тёмной теме карточка заметно светлее фона
    static let surface = Color.dyn(0xEEF0F3, 0x1A1B1F)
    static let surface2 = Color.dyn(0xE4E7EB, 0x16171A)
    static let line = Color.dyn(0xE4E6EA, 0x34363D)
    static let text = Color.dyn(0x15171C, 0xF2F0EC)
    static let text2 = Color.dyn(0x3A3E47, 0xD0CCC5)
    static let muted = Color.dyn(0x5E6370, 0xB3AFA8)   // контраст с фоном ≥ 6:1
    static let faint = Color.dyn(0x8C919C, 0x8A867F)   // подсказки в полях: ≥ 3,5:1
    static let accent = Color.dyn(0x2A47C9, 0x9AACFF)
    static let accentFill = Color.dyn(0x2A47C9, 0x3D5BE0)   // заливки с белым текстом
    /// 26.12 (владелец: «плохо видны кнопки»): второстепенная кнопка — свой цвет, видна и на белой карточке, и на фоне (--btn сайта).
    static let btn = Color.dyn(0xE4E7EE, 0x3A3D45)
    static let btnOn = Color.dyn(0xD8DCE5, 0x474B55)
    static let btnTint = Color.dyn(0xDFE3F3, 0x343F6E)
    static let btnTintOn = Color.dyn(0xCDD4EE, 0x3E4A80)
    static let accentSoft = Color.dyn(0xDFE3F3, 0x222944)
    static let accentSoft2 = Color.dyn(0xCDD4EE, 0x2B3459)
    static let hot = Color.dyn(0xE5533D, 0xFF7A66)
    /// Оранжевый — точка на карте «Рядом».
    static let orange = Color.dyn(0xFF7A2F, 0xFF8A45)
    static let ink = Color.dyn(0x15171C, 0xF2F0EC)       // «тёмные» кнопки; в тёмной теме — светлые
    static let onInk = Color.dyn(0xFFFFFF, 0x1E1F23)
    static let danger = Color.dyn(0xB42318, 0xFF8D7E)
    static let dangerSoft = Color.dyn(0xF3E0DA, 0x3A1E1E)
    static let warnSoft = Color.dyn(0xF2E8D6, 0x33290F)
    static let warn = Color.dyn(0xA65508, 0xF2B25C)       // «подождите»: нет сети, проверка
    static let good = Color.dyn(0x237A4A, 0x6CCB97)
    static let goodSoft = Color.dyn(0xDCE9DF, 0x142A1E)
    static let msgOut = Color.dyn(0xDCE1F3, 0x252D52)

    static let grad = LinearGradient(colors: [Color(hex: 0x3654D6), Color(hex: 0x2A47C9)], startPoint: .top, endPoint: .bottom)
    // 20.12 «чётко»: шапки страниц — ровный тёплый материал, без голубой и тёмно-синей подложки (никаких синих отсветов).
    static let gradSoft = LinearGradient(colors: [Color.dyn(0xFFFFFF, 0x2A2C31), Color.dyn(0xF3F4F7, 0x242529)], startPoint: .topLeading, endPoint: .bottomTrailing)

    // Тени мягкого материала: тёмная — снизу (чуть вправо), светлая — сверху. 21.12: почти без сдвига вбок — иначе левая
    // карточка ленты казалась светлее правой (слева от неё белый отсвет, справа от правой — тёмная тень).
    // 21.12 (владелец, вариант Б): в светлой теме — белые карточки на светло-сером, мягкая нейтральная тень без светлого отсвета.
    static let shDark = Color.dyn(0x141823, 0x0B0C0E, lightAlpha: 0.08)
    static let shLight = Color.dyn(0xFFFFFF, 0x34363D, lightAlpha: 0)
    /// Тонкий край приподнятых панелей: в светлой теме почти не виден, в тёмной — отделяет карточку от фона.
    static let edge = Color.dyn(0x000000, 0xFFFFFF).opacity(0.05)
    /// Приподнятая поверхность (карточки, панели, круглые кнопки).
    static var raised: some ShapeStyle {
        card.shadow(.drop(color: shDark, radius: 10, x: 2, y: 7)).shadow(.drop(color: shLight, radius: 9, x: -2, y: -5))
    }
    /// Слегка приподнятая (плашки, мелкие кнопки, карточки ленты).
    static var raisedSm: some ShapeStyle {
        card.shadow(.drop(color: shDark, radius: 6, x: 1, y: 4)).shadow(.drop(color: shLight, radius: 5, x: -1, y: -3))
    }
    /// Вдавленная поверхность (поля ввода, выбранные плашки, дорожки переключателей, рамка фото).
    static var sunken: some ShapeStyle {
        surface.shadow(.inner(color: shDark, radius: 4, x: 3, y: 3)).shadow(.inner(color: inLight, radius: 4, x: -3, y: -3))
    }
    /// 22.12: светлый край вдавленного. Внутренняя тень прозрачным цветом стирает заливку (поле становилось белым
    /// и пропадало на белой карточке), поэтому в светлой теме край — цветом самой заливки, в тёмной — прежний отсвет.
    static let inLight = Color.dyn(0xEEF0F3, 0x34363D)
    /// Залитая кобальтом кнопка с мягкой тенью.
    static var accentRaised: some ShapeStyle {
        accentFill.shadow(.drop(color: shDark, radius: 7, x: 4, y: 4)).shadow(.drop(color: shLight, radius: 7, x: -4, y: -4))
    }

    // Радиусы: --r-card, --r-md, --r-sm
    static let rCard: CGFloat = 28
    static let rSm: CGFloat = 14
}

// Шрифт сайта — Onest (OFL). Файлы — в Resources/Fonts, из переменного шрифта сайта: 400–800.
enum Onest {
    static func name(_ w: Font.Weight) -> String {
        switch w {
        case .medium: return "Onest-Medium"
        case .semibold: return "Onest-SemiBold"
        case .bold: return "Onest-Bold"
        case .heavy, .black: return "Onest-ExtraBold"
        default: return "Onest-Regular"
        }
    }
}

extension Font {
    /// Onest нужного размера; растёт вместе с системным размером текста.
    static func on(_ size: CGFloat, _ weight: Font.Weight = .regular, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(Onest.name(weight), size: size, relativeTo: style)
    }
}

// Кнопки: тёмная, фирменная (кобальт), мягкая (приподнятая, при нажатии вдавливается), line — как мягкая,
// мягкая фирменная (tint: приподнятая с синим текстом — «Предложить цену» рядом с «Написать»).
struct TButton: ButtonStyle {
    enum Kind { case dark, accent, soft, tint, line, warn, danger, red }
    var kind: Kind = .dark
    var height: CGFloat = 52
    var full = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.on(16, .semibold))
            .lineLimit(1).minimumScaleFactor(0.6)   // с самым крупным шрифтом надпись мельчает, а не обрезается
            .padding(.horizontal, full ? 14 : 22)
            .frame(maxWidth: full ? .infinity : nil)
            .frame(height: height)
            .foregroundStyle(fg)
            .background(bg(configuration.isPressed))
            .contentShape(Capsule())
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var fg: Color {
        switch kind {
        case .dark: return T.onInk
        case .accent: return .white
        case .soft: return T.text
        case .tint: return T.accent
        case .line: return T.text
        case .warn: return T.warn
        case .danger: return T.danger
        case .red: return .white
        }
    }

    /// Второстепенные кнопки при нажатии темнее, залитые — слегка тускнеют.
    @ViewBuilder private func bg(_ pressed: Bool) -> some View {
        switch kind {
        case .dark: Capsule().fill(T.ink.shadow(.drop(color: T.shDark, radius: 7, x: 4, y: 4))).opacity(pressed ? 0.85 : 1)
        case .accent: Capsule().fill(T.accentRaised).opacity(pressed ? 0.88 : 1)
        case .soft, .line: Capsule().fill(pressed ? T.btnOn : T.btn)
        case .tint: Capsule().fill(pressed ? T.btnTintOn : T.btnTint)
        case .warn: Capsule().fill(T.warnSoft)
        case .danger: Capsule().fill(T.dangerSoft)
        case .red: Capsule().fill(LinearGradient(colors: [Color(hex: 0xEC6A55), Color(hex: 0xD9442F)], startPoint: .top, endPoint: .bottom)).opacity(pressed ? 0.88 : 1)
        }
    }
}

// Карточка-панель: приподнятая мягкая поверхность, скругление 28, без обводки.
struct Panel: ViewModifier {
    var radius: CGFloat = T.rCard
    var padding: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(T.raised))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(T.edge, lineWidth: 1))
    }
}

extension View {
    func panel(radius: CGFloat = T.rCard, padding: CGFloat = 18) -> some View { modifier(Panel(radius: radius, padding: padding)) }
}

/// Переключатель мягкого стиля: вдавленная дорожка, приподнятый бегунок; включён — дорожка кобальтовая.
/// Для VoiceOver остаётся обычным переключателем (accessibilityRepresentation).
struct SoftToggle: ToggleStyle {
    /// На серой плашке вдавленная дорожка не видна — выключенный переключатель серый.
    var solid = false
    /// Только сам переключатель: подпись стоит рядом своей строкой, а эта — для VoiceOver.
    var bare = false
    func makeBody(configuration: Configuration) -> some View {
        let on = configuration.isOn
        return Button {
            Haptic.select()
            withAnimation(.snappy(duration: 0.22)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 10) {
                if !bare { configuration.label; Spacer(minLength: 0) }
                ZStack(alignment: on ? .trailing : .leading) {
                    if on { Capsule().fill(T.accentFill.shadow(.inner(color: .black.opacity(0.25), radius: 3, x: 2, y: 2))) }
                    else if solid { Capsule().fill(Color.dyn(0x8A909E, 0x5A5F6B)) }
                    else { Capsule().fill(T.sunken) }
                    Circle().fill(Color.dyn(0xFFFFFF, 0xE9EAED)).shadow(color: .black.opacity(0.22), radius: 1.5, y: 1)   // и в тёмной теме светлый: тёмный терялся
                        .frame(width: 24, height: 24).padding(3)
                }
                .frame(width: 52, height: 30)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// Переключатель без подписи на экране; title читает VoiceOver.
struct SoftSwitch: View {
    let title: String
    @Binding var isOn: Bool
    /// На белой плитке в тёмной теме вдавленная дорожка теряется — выключенный серый.
    var solid = false
    var body: some View { Toggle(title, isOn: $isOn).toggleStyle(SoftToggle(solid: solid, bare: true)).fixedSize() }
}

enum Fmt {
    // Форматтеры создаются один раз: создание дорогое, а цены и даты рисуются в каждой карточке и каждом пузыре.
    // NumberFormatter и DateFormatter потокобезопасны (Sendable), настройки после создания не меняются.
    private static let numbers: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = "\u{00A0}"
        f.maximumFractionDigits = 0
        f.locale = Locale(identifier: "ru_RU")
        return f
    }()
    static let ruDates: [String: DateFormatter] = Dictionary(uniqueKeysWithValues: ["d MMMM", "d MMMM yyyy", "d MMM", "HH:mm"].map { p in
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = p
        return (p, f)
    })

    /// «45 000»: разряды через неразрывный пробел.
    static func number(_ n: Int) -> String { numbers.string(from: NSNumber(value: n)) ?? String(n) }

    /// Набранная цена с пробелами: «89990» → «89 990».
    static func typed(_ s: String) -> String { let d = s.filter(\.isNumber); return Int(d).map(number) ?? d }

    /// «45 000 ₽», «35 000 ₽ / мес», «Цена не указана»
    static func price(_ value: Int?, unit: String? = nil) -> String {
        guard let value else { return "Цена не указана" }
        if value == 0 { return "Даром" }
        let base = "\(number(value))\u{00A0}₽"
        if let unit, !unit.isEmpty { return "\(base) / \(unit)" }
        return base
    }

    /// «31 декабря» — число и месяц не расходятся по строкам.
    static func dayMonth(_ ms: Double) -> String { (ruDates["d MMMM"]?.string(from: Date(timeIntervalSince1970: ms / 1000)) ?? "").replacingOccurrences(of: " ", with: "\u{00A0}") }

    /// «сегодня», «вчера», «3 ноября», «3 ноября 2025»
    static func day(_ ms: Double?) -> String {
        guard let ms else { return "" }
        let d = Date(timeIntervalSince1970: ms / 1000)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "сегодня" }
        if cal.isDateInYesterday(d) { return "вчера" }
        let p = cal.component(.year, from: d) == cal.component(.year, from: Date()) ? "d MMMM" : "d MMMM yyyy"
        return ruDates[p]?.string(from: d) ?? ""
    }

    /// «26 января» — просто число, и для будущего, и для сегодня («26 января выложим снова»).
    static func date(_ ms: Double?) -> String { ms.flatMap { ruDates["d MMMM"]?.string(from: Date(timeIntervalSince1970: $0 / 1000)) } ?? "" }

    /// «сегодня в 15:17»
    static func dayTime(_ ms: Double?) -> String {
        guard let ms else { return "" }
        let d = Date(timeIntervalSince1970: ms / 1000)
        return "\(day(ms)) в \(ruDates["HH:mm"]?.string(from: d) ?? "")"
    }

    /// Склонение: plural(5, "объявление", "объявления", "объявлений")
    static func plural(_ n: Int, _ one: String, _ few: String, _ many: String) -> String {
        let m10 = n % 10, m100 = n % 100
        if m10 == 1 && m100 != 11 { return one }
        if (2...4).contains(m10) && !(12...14).contains(m100) { return few }
        return many
    }

    /// «0:24», «1:00»
    static func duration(_ s: Double) -> String {
        let t = Int(s.rounded())
        return "\(t / 60):" + String(format: "%02d", t % 60)
    }

    /// «234 КБ», «4,2 МБ»
    static func bytes(_ n: Int) -> String {
        n >= 1_048_576 ? String(format: "%.1f МБ", Double(n) / 1_048_576).replacingOccurrences(of: ".", with: ",") : "\(max(1, n / 1024)) КБ"
    }
}

/// Лёгкое нажатие: плитка чуть уменьшается.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.985 : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Кнопка-надпись без подложки («Изменить», «Отозвать»): нажимается и место вокруг букв, а на экране она занимает столько же.
struct QuietStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.padding(.vertical, 12).padding(.horizontal, 6).contentShape(Rectangle()).padding(.vertical, -12).padding(.horizontal, -6)
            .opacity(configuration.isPressed ? 0.55 : 1)
    }
}

extension Binding where Value == String {
    /// Поле цены: на экране — с пробелами по тысячам, внутри — только цифры.
    var grouped: Binding<String> {
        Binding(get: { Fmt.typed(wrappedValue) }, set: { wrappedValue = String($0.filter(\.isNumber).prefix(11)) })
    }
}
