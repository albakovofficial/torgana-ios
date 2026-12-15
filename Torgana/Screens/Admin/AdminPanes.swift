import SwiftUI

// Вкладки карточки пользователя в модерации: объявления, жалобы (на него и его), журнал действий модераторов.

struct AdminUserListings: View {
    let items: [AdminListing]
    @EnvironmentObject private var nav: Nav

    var body: some View {
        if items.isEmpty {
            EmptyState(icon: "square.stack", title: "Объявлений нет", text: "Пользователь ещё ничего не размещал.")
        } else {
            VStack(spacing: 10) {
                ForEach(items) { i in
                    Button { nav.open(path: "/admin/l/\(i.id)") } label: { AdminListingRow(i: i) }.buttonStyle(PressStyle())
                }
            }
        }
    }
}

/// Строка объявления: фото, название, цена и город, статус и открытые жалобы.
struct AdminListingRow: View {
    let i: AdminListing
    var body: some View {
        HStack(spacing: 12) {
            RemoteImage(url: API.shared.media(i.photo)).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(i.title).font(.on(15, .bold)).foregroundStyle(T.text).lineLimit(2).multilineTextAlignment(.leading)
                Text([Fmt.price(i.price, unit: i.priceUnit), i.city ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.on(13)).foregroundStyle(T.muted).lineLimit(1)
                HStack(spacing: 6) {
                    pill(AdminStatus.label(i.status, final: i.rejectFinal), tone: tone)
                    if let n = i.reports, n > 0 { pill("Жалоб: \(n)", tone: T.warn) }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(T.faint)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.line, lineWidth: 1))
    }

    private var tone: Color {
        switch i.status {
        case "active": T.good
        case "pending", "scheduled": T.accent
        case "rejected": T.danger
        default: T.muted
        }
    }

    private func pill(_ t: String, tone: Color) -> some View {
        Text(t).font(.on(11.5, .bold)).foregroundStyle(tone).padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(tone.opacity(0.12)))
    }
}

struct AdminUserReports: View {
    let d: AdminUserData
    @EnvironmentObject private var nav: Nav

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            section("На его объявления", d.reports.against, mine: false, empty: "Жалоб на объявления нет.")
            section("Его жалобы", d.reports.by, mine: true, empty: "Сам не жаловался.").padding(.top, 8)
        }
    }

    @ViewBuilder private func section(_ title: String, _ items: [AdminReport], mine: Bool, empty: String) -> some View {
        Text(title).font(.on(18, .heavy)).foregroundStyle(T.text)
        if items.isEmpty {
            Text(empty).font(.on(14)).foregroundStyle(T.muted)
        } else {
            ForEach(items) { r in
                Button { nav.open(path: "/admin/l/\(r.listing.id)") } label: { row(r, mine: mine) }.buttonStyle(PressStyle())
            }
        }
    }

    private func row(_ r: AdminReport, mine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(r.reason).font(.on(15, .bold)).foregroundStyle(T.text)
            if let t = r.text, !t.isEmpty { Text(t).font(.on(14)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
            Text(["«\(r.listing.title)»", mine ? "пожаловался(ась)" : "от \(r.from?.name ?? "пользователя")", Fmt.dayTime(r.at),
                  r.resolvedAt != nil ? "закрыта: \(r.resolution ?? "")" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.on(12.5)).foregroundStyle(T.muted)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .opacity(r.resolvedAt != nil ? 0.6 : 1)
    }
}

/// Журнал действий модераторов (logRow сайта): точка-тон, что сделал, с чем, причина, кто и когда.
struct AdminLogList: View {
    let items: [AdminLogItem]
    var empty = "Действия модераторов с этим пользователем появятся здесь."
    @EnvironmentObject private var nav: Nav

    var body: some View {
        if items.isEmpty {
            EmptyState(icon: "list.bullet.rectangle", title: "Пока пусто", text: empty)
        } else {
            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                    if i > 0 { Divider().overlay(T.line).padding(.leading, 34) }
                    row(e)
                }
            }
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(T.card))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        }
    }

    private func row(_ e: AdminLogItem) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(AdminLogText.tone(e.action) ?? T.faint).frame(width: 8, height: 8).padding(.top, 6)
            VStack(alignment: .leading, spacing: 4) {
                (Text(AdminLogText.text(e)).font(.on(14.5, .bold)) + Text(e.listing.map { " «\($0.title)»" } ?? "").font(.on(14.5)))
                    .foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                    .onTapGesture { if let l = e.listing { nav.push(.admin(.listing(l.id))) } }
                if let r = e.reason { Text(r).font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 6) {
                    if let a = e.admin { Avatar(name: a.name, url: a.avatar, size: 18) }
                    Text("\(e.admin?.name ?? "модератор удалён") · \(Fmt.dayTime(e.at))").font(.on(12.5)).foregroundStyle(T.muted)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
    }
}
