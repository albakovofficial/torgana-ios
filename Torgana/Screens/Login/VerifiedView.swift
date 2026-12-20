import SwiftUI

/// «Почта подтверждена» после кода (по видео владельца; на сайте — verifiedPage в code.js): большая галочка с
/// расходящимся кольцом, приветствие, две строки с галочками, «Продолжить» → «Входим…» со знаком и лента.
struct VerifiedView: View {
    let email: String
    let name: String?
    let next: () async -> Void
    @State private var shown = false
    @State private var pulse = false
    @State private var going = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ZStack {
                    Circle().strokeBorder(T.good.opacity(0.35), lineWidth: 2).frame(width: 94, height: 94)
                        .scaleEffect(pulse ? 1.25 : 0.92).opacity(pulse ? 0 : 1)
                    Circle().fill(LinearGradient(colors: [Color(hex: 0x3FD47A), Color(hex: 0x1E9E52)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 76, height: 76)
                        .overlay(Image(systemName: "checkmark").font(.system(size: 32, weight: .heavy)).foregroundStyle(.white))
                        .shadow(color: Color(hex: 0x1E9E52).opacity(0.35), radius: 14, y: 12)
                        .scaleEffect(shown ? 1 : 0.3).opacity(shown ? 1 : 0)
                        .animation(.spring(response: 0.5, dampingFraction: 0.55).delay(0.1), value: shown)
                }
                .frame(height: 100)
                .padding(.top, 40)
                Text("Почта подтверждена").font(.on(26, .heavy)).foregroundStyle(T.text).padding(.top, 14)
                Text("Добро пожаловать в Торгану\(name.map { ", \($0)" } ?? "")! Эта почта — для входа и важных писем.")
                    .font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(.top, 6).padding(.horizontal, 16)
                VStack(spacing: 10) {
                    row(0, icon: "envelope", title: "Почта подтверждена", sub: email)
                    row(1, icon: "person", title: "Профиль готов", sub: "Можно писать продавцам и размещать объявления")
                }
                .padding(.top, 22)
                Button {
                    guard !going else { return }
                    going = true
                    Task { await next() }
                } label: {
                    HStack(spacing: 6) { Text("Продолжить"); Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)) }
                }
                .buttonStyle(TButton(kind: .dark, height: 54))
                .disabled(going)
                .padding(.top, 20)
                .modifier(Appear(on: shown, delay: 0.65))
            }
            .padding(.horizontal, 22).padding(.bottom, 30)
        }
        .onAppear {
            shown = true
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).delay(0.4).repeatForever(autoreverses: false)) { pulse = true }
        }
    }

    private func row(_ n: Int, icon: String, title: String, sub: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(T.text2)
                .frame(width: 36, height: 36).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(T.raised))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.on(14.5, .bold)).foregroundStyle(T.text)
                Text(sub).font(.on(12.5)).foregroundStyle(T.muted).lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(Circle().fill(T.good))
                .scaleEffect(shown ? 1 : 0.2).opacity(shown ? 1 : 0)
                .animation(.spring(response: 0.35, dampingFraction: 0.5).delay(0.7 + 0.15 * Double(n)), value: shown)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.sunken))
        .modifier(Appear(on: shown, delay: 0.35 + 0.15 * Double(n)))
        .accessibilityElement(children: .combine)
    }
}

/// Строка проявляется из размытия и чуть снизу.
private struct Appear: ViewModifier {
    let on: Bool
    let delay: Double
    func body(content: Content) -> some View {
        content.blur(radius: on ? 0 : 8).opacity(on ? 1 : 0).offset(y: on ? 0 : 6)
            .animation(.easeOut(duration: 0.45).delay(delay), value: on)
    }
}
