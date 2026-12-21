import SwiftUI

// 16.12, решения владельца: описание магазина сворачивается (AirAboutText); «Написать продавцу» — синий круг справа от имени (вариант A «Кружок»),
// меню «⋯» — стеклянная карточка с круглыми действиями сверху и красными капсулами ниже (вариант C «Капсулы»).

/// Синий круг «Написать» справа от имени продавца.
struct AirWriteCircle: View {
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "message.fill").font(.system(size: 21, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 54, height: 54)
                .background(Circle().fill(T.grad))
                .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 3))
                .shadow(color: Color(hex: 0x2A47C9).opacity(0.38), radius: 12, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Меню «⋯» — карточка под кнопкой в правом верхнем углу; затемнение вокруг закрывает её.
struct AirCapsMenu: View {
    struct Danger: Identifiable { let id: String; let icon: String; let title: String; let run: @MainActor () -> Void }
    let url: URL
    let title: String
    var write: (@MainActor () -> Void)? = nil
    var danger: [Danger] = []
    let close: @MainActor () -> Void
    @EnvironmentObject private var app: AppState

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color(hex: 0x1C1B19).opacity(0.32).ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityLabel("Закрыть меню")
                .accessibilityAddTraits(.isButton)
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 0) {
                    ShareLink(item: url, subject: Text(title)) { circle("square.and.arrow.up", Color(hex: 0x2A47C9), "Поделиться") }
                    Button { UIPasteboard.general.url = url; app.show("Ссылка скопирована"); close() } label: { circle("link", Color(hex: 0x7B61F0), "Ссылка") }
                    if let write { Button { close(); write() } label: { circle("message.fill", Color(hex: 0x27A06A), "Написать") } }
                }
                .buttonStyle(.plain)
                if !danger.isEmpty {
                    VStack(spacing: 6) {
                        ForEach(danger) { d in
                            Button { close(); d.run() } label: {
                                Label(d.title, systemImage: d.icon).font(.on(15, .bold)).foregroundStyle(Color(hex: 0xB42318))
                                    .labelStyle(TightLabel())
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).frame(height: 46)
                                    .background(Capsule().fill(Color(hex: 0xFFF1EF)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 12)
            .frame(width: 280)
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.regularMaterial))
            .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card.opacity(0.7)))
            .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
            .shadow(color: Color(hex: 0x1C1B19).opacity(0.22), radius: 30, y: 16)
            .padding(.trailing, 16).padding(.top, 64)
            .transition(.scale(scale: 0.9, anchor: .topTrailing).combined(with: .opacity))
        }
    }

    private func circle(_ icon: String, _ color: Color, _ label: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(.white)
                .frame(width: 52, height: 52).background(Circle().fill(color))
            Text(label).font(.on(12.5, .bold)).foregroundStyle(T.text).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }
}

/// Описание магазина: свёрнуто до 4 строк, «Ещё» / «Свернуть» — только когда текст не помещается (16.12, как на сайте).
struct AirAboutText: View {
    let text: String
    @State private var open = false
    @State private var full: CGFloat = 0
    @State private var cut: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            para.lineLimit(open ? nil : 4)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if !open { cut = $0 } }
                .background(alignment: .topLeading) {
                    // Полная высота текста — невидимой копией, чтобы понять, обрезан ли он.
                    para.hidden().accessibilityHidden(true)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { full = $0 }
                }
            if full > cut + 2 || open {
                Button(open ? "Свернуть" : "Ещё") { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } }
                    .font(.on(14, .bold)).foregroundStyle(T.accent)
                    .buttonStyle(.plain)
                    .accessibilityHint(open ? "Свернуть описание" : "Показать описание целиком")
            }
        }
    }

    private var para: some View {
        Text(text).font(.on(14.5)).foregroundStyle(T.text).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
    }
}
