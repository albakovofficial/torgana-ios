import SwiftUI

/// Экран «Выключите VPN» на весь дисплей (как окно сайта, vpn.js). Закрыть нельзя — только выключить VPN и нажать кнопку.
struct VpnView: View {
    @ObservedObject var check: VpnCheck
    @State private var still = false
    @State private var shake = 0

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            if let pic = SectionPic.sub("novpn") { Image(uiImage: pic).resizable().scaledToFit().frame(height: 140).accessibilityHidden(true) }
            Text("Выключите VPN").font(.on(30, .heavy)).kerning(-0.9).foregroundStyle(T.text).padding(.top, 26)
                .accessibilityAddTraits(.isHeader)
            Text("Торгана открывается только без VPN. Выключите его и нажмите «Повторить попытку».")
                .font(.on(16.5)).lineSpacing(3).foregroundStyle(T.muted).padding(.top, 12)
            Button("Повторить попытку") {
                if check.retry() { Haptic.success() } else { still = true; Haptic.select(); withAnimation(.linear(duration: 0.4)) { shake += 1 } }
            }
            .buttonStyle(TButton(kind: .accent, height: 56)).padding(.top, 28)
            Text(still ? "VPN ещё включён. Выключите его и попробуйте снова." : "VPN выключают в приложении, через которое его включали, или в Настройках iPhone.")
                .font(.on(14, still ? .semibold : .regular)).foregroundStyle(still ? T.sale : T.muted)
                .frame(minHeight: 44, alignment: .top).padding(.top, 14)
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
