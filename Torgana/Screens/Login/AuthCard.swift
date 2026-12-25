import SwiftUI

// Простая карточка с логотипом — «Ссылка устарела» (Forgot.swift). Вход и пароли — FigureCard.swift.

/// Карточка: заливка, тонкая рамка, скругление 26. Синих свечений и цветных теней нет.
struct AuthCard<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) { content() }
            .padding(.horizontal, 20).padding(.vertical, 24)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raised)
                .shadow(color: Color(hex: 0x101318).opacity(0.05), radius: 20, y: 10))   // 1.4: без рамки, мягкая тень (вариант 1 владельца)
    }
}

/// Шапка карточки (1.4, вариант 1 владельца 14.12): знак на белой плитке, под ним по центру заголовок и пояснение.
struct AuthHead: View {
    let title: String
    let sub: String

    var body: some View {
        VStack(spacing: 14) {
            BrandTile(size: 64)
                .overlay(RoundedRectangle(cornerRadius: 64 * 0.225, style: .continuous).strokeBorder(Color.black.opacity(0.06), lineWidth: 1))
            VStack(spacing: 4) {
                Text(title).font(.on(28, .heavy)).foregroundStyle(T.text).kerning(-0.6)
                Text(sub).font(.on(15)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
    }
}
