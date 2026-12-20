import SwiftUI

/// Полоса над экранами, пока нет интернета («Ожидание сети…» в Telegram): что показано — из памяти, неотправленное уйдёт само.
/// Сеть вернулась — на полторы секунды «Снова в сети» и полоса уходит. Встаёт в безопасную зону сверху (safeAreaInset),
/// поэтому ничего не перекрывает: шапки экранов опускаются под неё.
struct OfflineBanner: View {
    @ObservedObject private var net = Connectivity.shared
    @State private var back = false     // только что вернулась — показать «Снова в сети»

    var body: some View {
        Group {
            if !net.online || back {
                HStack(spacing: 8) {
                    Image(systemName: net.online ? "checkmark.circle.fill" : "wifi.slash")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(net.online ? T.good : T.warn)
                        .contentTransition(.symbolEffect(.replace))
                    Text(net.online ? "Снова в сети" : "Нет интернета — неотправленное уйдёт само")
                        .font(.on(13, .semibold)).foregroundStyle(T.text2).lineLimit(1).minimumScaleFactor(0.85)
                }
                .padding(.horizontal, 14).frame(height: 30)
                .background(Capsule().fill(T.raised).shadow(color: Color(hex: 0x101010).opacity(0.08), radius: 8, y: 3))
                .overlay(Capsule().strokeBorder(T.line, lineWidth: 1))
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: net.online)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: back)
        .onChange(of: net.online) { _, up in
            guard up else { back = false; return }
            back = true
            Haptic.soft()
        }
        .task(id: back) {
            guard back else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { back = false }
        }
    }
}
