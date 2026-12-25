import SwiftUI

/// Экран «Выключите VPN» на весь дисплей (как окно сайта, vpn.js). Закрыть нельзя — только выключить VPN и нажать кнопку.
struct VpnView: View {
    @ObservedObject var check: VpnCheck
    @Environment(\.openURL) private var openURL
    @State private var still = false
    @State private var shake = 0

    private func vk() { if let u = VpnCheck.vk { openURL(u) } }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            if let pic = SectionPic.sub("novpn") { Image(uiImage: pic).resizable().scaledToFit().frame(height: 140).accessibilityHidden(true) }
            Text("Похоже, включён VPN").font(.on(28, .heavy)).kerning(-0.9).foregroundStyle(T.text).padding(.top, 26)
                .accessibilityAddTraits(.isHeader)
            Text("С ним Торгана не открывается.\nОтключите его и вернитесь сюда.")
                .font(.on(16.5)).lineSpacing(3).foregroundStyle(T.muted).padding(.top, 12)
            Button("Повторить попытку") {
                if check.retry() { Haptic.success() } else { still = true; Haptic.select(); withAnimation(.linear(duration: 0.4)) { shake += 1 } }
            }
            .buttonStyle(TButton(kind: .accent, height: 56)).padding(.top, 28)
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
        .modifier(VpnShake(turns: CGFloat(shake)))
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(T.bg.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

private struct VpnShake: GeometryEffect {
    var turns: CGFloat
    var animatableData: CGFloat { get { turns } set { turns = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform { ProjectionTransform(CGAffineTransform(translationX: 7 * sin(turns * .pi * 4), y: 0)) }
}
