import SwiftUI

// 16.12, вариант A «Стопка» (выбор владельца): пока своих объявлений нет — заготовки карточек веером,
// «Ваше первое объявление», три шага и одна кнопка. Как на сайте (mylist.js, firstListing).
struct FirstListingCard: View {
    let action: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack(alignment: .top) {
                ghost(Color.dyn(0xE3E5F0, 0x26304F)).rotationEffect(.degrees(-9)).offset(x: -58, y: 18)
                ghost(Color.dyn(0xFFE9E4, 0x26304F)).rotationEffect(.degrees(8)).offset(x: 58, y: 18)
                ghost(nil)
                Image(systemName: "plus").font(.system(size: 20, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Circle().fill(Color(hex: 0x2A47C9)))
                    .shadow(color: Color(hex: 0x2A47C9).opacity(0.4), radius: 9, y: 8)
                    .offset(y: 40)
            }
            .frame(maxWidth: .infinity).frame(height: 176)
            .accessibilityHidden(true)
            VStack(spacing: 6) {
                Text("Ваше первое объявление").font(.on(21, .heavy)).foregroundStyle(T.text)
                Text("Бесплатно и без лимитов. Модератор проверит за несколько часов.")
                    .font(.on(14.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 0) {
                step(1, "Фото"); step(2, "Цена и город"); step(3, "Готово")
            }
            Button(action: action) {
                Label("Разместить объявление", systemImage: "plus").font(.on(16, .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(Capsule().fill(T.grad))
                    .shadow(color: Color(hex: 0x2A47C9).opacity(0.32), radius: 12, y: 8)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18).padding(.top, 24).padding(.bottom, 18)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.06), radius: 14, y: 8)
    }

    /// Заготовка карточки: фото и две строки-полоски. nil — средняя, с градиентом.
    private func ghost(_ fill: Color?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let fill { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(fill) }
                else { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LinearGradient(colors: [Color.dyn(0xDCE0EE, 0x26304F), Color.dyn(0xF1E8FF, 0x2B2F52)], startPoint: .topLeading, endPoint: .bottomTrailing)) }
            }
            .frame(height: 100)
            Capsule().fill(Color.dyn(0xDCE3F5, 0x2E3757)).frame(width: 80, height: 10).padding(.top, 10).padding(.leading, 2)
            Capsule().fill(Color.dyn(0xE8ECF7, 0x2E3757)).frame(width: 52, height: 8).padding(.top, 6).padding(.leading, 2)
        }
        .padding(8).frame(width: 132, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.raised))
        .shadow(color: Color(hex: 0x8A8378).opacity(0.14), radius: 15, y: 14)
    }

    private func step(_ n: Int, _ title: String) -> some View {
        VStack(spacing: 6) {
            Text("\(n)").font(.on(13, .heavy)).foregroundStyle(T.accent)
                .frame(width: 28, height: 28).background(Circle().fill(T.accentSoft))
            Text(title).font(.on(12.5, .bold)).foregroundStyle(T.text2).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}
