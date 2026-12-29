import SwiftUI

/// Согласия при регистрации (30.12) — каждое своей галочкой, как на сайте (AGREE в authcard.js): согласие на обработку данных нельзя
/// соединять с другими документами, а показ данных всем — ещё одно отдельное (ст. 9 и 10.1 закона № 152-ФЗ).
/// Квадратик — отдельная кнопка: нажатие по ссылке открывает документ, а не ставит галочку.
struct FigureAgree: View {
    enum Item: String, CaseIterable, Identifiable {
        case rules, consent, `public`
        var id: String { rawValue }
        var text: LocalizedStringKey {
            switch self {
            case .rules: "Принимаю [соглашение](torgana-doc://terms) и [правила](torgana-doc://rules)"
            case .consent: "Согласие на [обработку моих данных](torgana-doc://consent)"
            case .public: "Согласие на [показ имени и фото всем](torgana-doc://public)"
            }
        }
        var spoken: String {
            switch self {
            case .rules: "Принимаю соглашение и правила"
            case .consent: "Согласие на обработку моих данных"
            case .public: "Согласие на показ имени и фото всем"
            }
        }
    }

    @ObservedObject var card: FigureModel
    var openDoc: (String) -> Void = { _ in }

    private static let row: CGFloat = 24
    private static let gap: CGFloat = 10
    static let height = row * CGFloat(Item.allCases.count) + gap * CGFloat(Item.allCases.count - 1)

    var body: some View {
        VStack(alignment: .leading, spacing: Self.gap) {
            ForEach(Item.allCases) { line($0) }
        }
    }

    private func line(_ item: Item) -> some View {
        let on = card.agreed.contains(item)
        return HStack(spacing: 11) {
            Button { if on { card.agreed.remove(item) } else { card.agreed.insert(item) }; Haptic.tap() } label: {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(on ? AnyShapeStyle(T.accentFill) : AnyShapeStyle(FigFX.well))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(T.muted.opacity(on ? 0 : 0.85), lineWidth: 1.3))
                    .overlay { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white).scaleEffect(on ? 1 : 0.3).opacity(on ? 1 : 0) }
                    .frame(width: Self.row, height: Self.row)
                    .frame(width: 44, height: Self.row + Self.gap).contentShape(Rectangle()).padding(.horizontal, -10).padding(.vertical, -Self.gap / 2)
                    .animation(.spring(response: 0.35, dampingFraction: 0.6), value: on)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.spoken)
            .accessibilityValue(on ? "отмечено" : "не отмечено")
            .accessibilityIdentifier("auth-agree-\(item.rawValue)")
            Text(item.text)
                .font(.on(12.5, .medium)).foregroundStyle(T.muted).tint(T.accent).lineLimit(1).minimumScaleFactor(0.8)
                .environment(\.openURL, OpenURLAction { url in openDoc(url.host ?? ""); return .handled })
            Spacer(minLength: 0)
        }
        .frame(height: Self.row)
        // Нажали кнопку раньше времени — вздрагивают только неотмеченные строки.
        .modifier(FigKick(t: on ? 0 : card.nudge, keys: [(0, 0), (0.2, -6), (0.4, 5), (0.6, -3), (0.8, 2), (1, 0)], how: .slide))
        .animation(.linear(duration: 0.38), value: card.nudge)
    }
}
