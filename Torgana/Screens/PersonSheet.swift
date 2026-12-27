import SwiftUI

// 21.12: уровни репутации убраны — вместо них отзывы о продавце (Reviews.swift). Здесь — ссылка на статью
// «Сделки и отзывы» и карточка собеседника в переписке.

/// «Как работают отзывы» — статья «Сделки и отзывы» (/page/deals).
struct ReviewsHowLink: View {
    @EnvironmentObject private var nav: Nav

    var body: some View {
        Button { nav.push(.page("deals")) } label: {
            HStack(spacing: 12) {
                Image(systemName: "info").font(.system(size: 13, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Circle().fill(T.accentFill))
                Text("Как работают отзывы").font(.on(15.5, .bold)).foregroundStyle(T.text)
                Spacer()
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
            }
            .padding(.horizontal, 16).frame(minHeight: 52)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.sunken))
        }
        .buttonStyle(.plain)
    }
}

/// Переписка: нажали на имя (решение 27.11) — карточка собеседника: оценка по отзывам (21.12), «Телефон подтверждён»,
/// частые метки, жалобы, напоминание о безопасности, «Отзывы о продавце» и «Профиль и все объявления».
struct ChatPersonSheet: View {
    let person: Person
    /// Я — покупатель (подсказка о безопасности — для покупателя или для продавца).
    let buyer: Bool
    let openProfile: () -> Void
    var openReviews: () -> Void = {}
    @State private var user: PublicUser?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Avatar(name: person.name, url: person.avatar, size: 48, style: person.style).padding(person.style?.frameId == nil ? 0 : 10)
                    VStack(alignment: .leading, spacing: 4) {
                        ShinyName(text: person.name, id: person.style?.nameId, size: 19)
                        if user?.badges?.phone == true {
                            Pill(icon: "checkmark", text: "Телефон подтверждён", tint: T.good, fill: AnyShapeStyle(T.goodSoft), iconFill: AnyShapeStyle(T.good))
                        }
                    }
                }
                if let user {
                    RatingCard(rep: user.rep, onAll: buyer ? openReviews : nil)
                        .padding(16).background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.raised))
                } else if failed {
                    Text("Не удалось загрузить отзывы").font(.on(14)).foregroundStyle(T.muted)
                } else {
                    LoadingView()
                }
                Label(buyer ? "Не переходите в мессенджеры и не вносите предоплату — общайтесь здесь."
                            : "Не называйте коды из СМС и не переходите по ссылкам «для получения оплаты».", systemImage: "shield.fill")
                    .font(.on(13.5)).foregroundStyle(T.text2)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.sunken))
                Button(action: openProfile) {
                    HStack(spacing: 4) {
                        Text("Профиль и все объявления").font(.on(15.5, .semibold))
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                    }
                    .foregroundStyle(T.accent)
                }
                .buttonStyle(.plain)
            }
            .padding(20)
        }
        .background(T.bg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task {
            do { user = try await API.shared.get("/api/users/\(person.id)", as: UserResponse.self).user }
            catch is CancellationError {}
            catch { failed = true }
        }
    }
}
