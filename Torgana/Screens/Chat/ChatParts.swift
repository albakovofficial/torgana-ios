import SwiftUI

// Мелкие части переписки: перевёрнутая лента, свайп «ответить», точки «печатает…», раскладка пузыря.
extension View {
    /// Перевернуть по вертикали — для «перевёрнутой» переписки (низ — начало прокрутки).
    func flipped() -> some View { scaleEffect(x: 1, y: -1, anchor: .center) }
}

// Свайп пузыря вправо — ответить на это сообщение. Стрелка проявляется и растёт; на пороге (60) — мягкий отклик,
// дальше — «резинка». Отпустили за порогом — ответ.
struct SwipeToReply: ViewModifier {
    let enabled: Bool
    let action: () -> Void
    @State private var dx: CGFloat = 0
    @State private var armed = false

    private static let threshold: CGFloat = 60

    func body(content: Content) -> some View {
        content
            .offset(x: dx)
            .overlay(alignment: .leading) {
                if dx > 8 {
                    Image(systemName: "arrowshape.turn.up.left.fill").font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(armed ? .white : T.accent)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(armed ? AnyShapeStyle(T.grad) : AnyShapeStyle(T.accentSoft)))
                        .scaleEffect(armed ? 1 : 0.6 + 0.4 * min(dx / Self.threshold, 1))
                        .opacity(Double(min(dx / Self.threshold, 1)))
                        .offset(x: -38)
                        .animation(.spring(response: 0.25, dampingFraction: 0.6), value: armed)
                }
            }
            .simultaneousGesture(drag, including: enabled ? .all : .subviews)
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) * 1.5, v.translation.width > 0 else { return }
                let t = v.translation.width
                dx = t < Self.threshold ? t : Self.threshold + (t - Self.threshold) * 0.25
                let now = t >= Self.threshold
                if now != armed { armed = now; if now { Haptic.soft() } }
            }
            .onEnded { _ in
                if armed { action() }
                armed = false
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { dx = 0 }
            }
    }
}

/// «печатает» и три точки, которые по очереди загораются (как в мессенджерах). С «Уменьшить движение» — без мигания.
struct TypingLabel: View {
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        HStack(spacing: 6) {
            Text("печатает").font(.on(13.5, .semibold))
            TimelineView(.periodic(from: .now, by: 0.3)) { ctx in
                let n = reduce ? -1 : Int(ctx.date.timeIntervalSinceReferenceDate / 0.3) % 3
                HStack(spacing: 3) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().frame(width: 4.5, height: 4.5).opacity(n < 0 || i == n ? 1 : 0.35)
                            .offset(y: i == n ? -1.5 : 0)
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: n)
            }
        }
        .foregroundStyle(T.accent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Печатает")
    }
}

extension String {
    /// «вчера» → «Вчера» (разделитель дней в переписке).
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// Пузырь по ширине содержимого (а не на всю ширину): строки — слева. Время стоит снаружи, сбоку от пузыря (ChatView);
/// lastTrailing — последняя строка справа (подпись «Ответ: … · видно только магазину»).
struct BubbleStack: Layout {
    var spacing: CGFloat = 5
    var lastTrailing = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        let width = sizes.map(\.width).max() ?? 0
        let height = sizes.map(\.height).reduce(0, +) + spacing * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(ProposedViewSize(width: bounds.width, height: nil))
            let x = lastTrailing && i == subviews.count - 1 ? bounds.maxX - size.width : bounds.minX
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            y += size.height + spacing
        }
    }
}

/// Ссылка, по которой хотят перейти из переписки, — для окна-предупреждения (.sheet(item:)).
struct LeaveLink: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
