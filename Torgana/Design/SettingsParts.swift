import SwiftUI

/// Группа строк, как в «Настройках» iPhone: белая карточка с обводкой, скругление 20, тонкие разделители.
struct SettingsGroup<Content: View>: View {
    var title: String? = nil
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title.uppercased()).font(.on(12, .semibold)).kerning(0.5).foregroundStyle(T.muted).padding(.horizontal, 4)
            }
            VStack(spacing: 0) { content() }
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

/// Строка настроек: цветной квадрат со значком (белый значок, как в «Настройках» iPhone), название, пояснение, справа — счётчик и стрелка.
struct SettingsRow: View {
    let icon: String
    let color: Color
    let title: String
    var sub: String? = nil
    var badge = 0
    /// Статус словами справа («Готово», «На проверке») и замок вместо стрелки, если раздел пока закрыт.
    var status: RowStatus? = nil
    var locked = false
    var last = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(color))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.on(15.5, .medium)).foregroundStyle(T.text).lineLimit(1)
                    if let sub, !sub.isEmpty { Text(sub).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
                }
                Spacer(minLength: 6)
                CountBadge(n: badge)
                if let status {
                    Text(status.text).font(.on(12, .bold)).foregroundStyle(status.tone.ink)
                        .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(status.tone.fill))
                }
                Image(systemName: locked ? "lock.fill" : "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 14).frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowPress())
        .overlay(alignment: .bottom) { if !last { T.line.opacity(0.6).frame(height: 1).padding(.leading, 58) } }
    }
}

/// Статус строки: текст и тон (зелёный — готово, жёлтый — ждём, красный — исправить, серый — не начато).
struct RowStatus {
    enum Tone {
        case ok, wait, bad, off
        var ink: Color { switch self { case .ok: return T.good; case .wait: return Color.dyn(0x9A6A00, 0xF0C15A); case .bad: return T.danger; case .off: return T.muted } }
        var fill: Color { switch self { case .ok: return T.goodSoft; case .wait: return T.warnSoft; case .bad: return T.dangerSoft; case .off: return T.surface } }
    }
    let text: String
    let tone: Tone
}

/// Поле формы: подпись сверху, под ней ввод (профиль, витрина, проверка ИП).
struct LabeledField<Content: View>: View {
    let label: String
    var hint: String? = nil
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.on(14, .semibold)).foregroundStyle(T.text)
            content()
            if let hint { Text(hint).font(.on(12.5)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

/// Цвета значков настроек (насыщенные, как в iOS).
enum Tint {
    static let sky = Color(hex: 0x2E8BEA)
    static let green = Color(hex: 0x2FA45F)
    static let red = Color(hex: 0xE5484D)
    static let violet = Color(hex: 0x8A5CF0)
    static let orange = Color(hex: 0xE9A23B)
    static let gray = Color(hex: 0x7A8094)
}
