import SwiftUI

/// Экран «Выключите VPN» на весь дисплей (как окно сайта, vpn.js). Закрыть нельзя — только выключить VPN и нажать кнопку.
struct VpnView: View {
    @ObservedObject var check: VpnCheck
    @Environment(\.openURL) private var openURL
    @State private var still = false
    @State private var phase = SendButton.Phase.idle
    @State private var tint = FigTint.blue
    @State private var glyph = true
    @State private var mark = false
    @State private var tick: CGFloat = 0
    @State private var cross: CGFloat = 0
    @State private var shake: CGFloat = 0
    @State private var title = "Похоже, включён VPN"

    private func vk() { if let u = VpnCheck.vk { openURL(u) } }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            ZStack(alignment: .top) {
                Ellipse().fill(tint == .green ? FigFX.green.opacity(0.52) : tint == .red ? FigFX.crimson.opacity(0.52) : Color(hex: 0x2A47C9, alpha: 0.5)).frame(width: 62, height: 15).blur(radius: 8).padding(.top, 94)
                FigureView(fig: .net, tint: tint, glyph: glyph, check: tick, cross: cross, mark: mark)
                    .modifier(FigKick(t: shake, keys: [(0, 0), (0.16, -7), (0.33, 6), (0.5, -4), (0.66, 2.5), (0.83, -1), (1, 0)], how: .turn))
                    .animation(.linear(duration: 0.62), value: shake)
            }
            .frame(height: 112).scaleEffect(1.15)
            Text(title).font(.on(28, .heavy)).kerning(-0.9).foregroundStyle(T.text).padding(.top, 26)
                .id(title).transition(.figText(1))
                .accessibilityAddTraits(.isHeader)
            Text("С ним Торгана не открывается.\nОтключите его и вернитесь сюда.")
                .font(.on(16.5)).lineSpacing(3).foregroundStyle(T.muted).padding(.top, 12)
            SendButton(title: "Повторить попытку", phase: phase, height: 56) { Task { await retry() } }.padding(.top, 28)
            Button("Поддержка") {
                guard let mail = VpnCheck.mail else { return vk() }
                openURL(mail) { opened in if !opened { vk() } }   // почта на iPhone не настроена
            }
            .buttonStyle(TButton(kind: .soft, height: 56)).padding(.top, 10)
            Text(still ? "VPN всё ещё работает" : " ").font(.on(14.5, .semibold)).foregroundStyle(T.sale).padding(.top, 14)
                .accessibilityHidden(!still)
            Spacer(minLength: 24)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 400)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.bg.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    /// VPN выключен — глобус зеленеет и Торгана открывается; ещё работает — краснеет и вздрагивает.
    private func retry() async {
        still = false
        phase = .busy
        try? await Task.sleep(for: .milliseconds(420))
        mark = false; tick = 0; cross = 0
        guard !VpnCheck.isOn else {
            Haptic.error()
            phase = .idle
            shake += 1
            withAnimation(.easeInOut(duration: 0.3)) { tint = .red; glyph = false; title = "VPN ещё включён"; still = true }
            try? await Task.sleep(for: .milliseconds(140))
            mark = true
            withAnimation(.easeOut(duration: 0.27)) { cross = 1 }
            try? await Task.sleep(for: .milliseconds(1400))
            withAnimation(.easeInOut(duration: 0.24)) { tint = .blue; glyph = true; mark = false }
            return
        }
        phase = .ok
        Haptic.success()
        withAnimation(.easeInOut(duration: 0.24)) { tint = .green; glyph = false; title = "Всё в порядке" }
        mark = true
        withAnimation(.easeOut(duration: 0.24).delay(0.15)) { tick = 1 }
        try? await Task.sleep(for: .milliseconds(450))
        _ = check.retry()
        phase = .idle
    }
}
