import SwiftUI

/// Карточка объявления (16.12, вариант C «Цена на фото»): фото 3:4 целиком (вертикальное заполняет карточку, остальное —
/// на размытой подложке), цена капсулой на фото (скидка — коралловой, «Даром» — зелёной), «−N%» слева сверху;
/// под фото — название с характеристикой, город и дата, продавец с монетой уровня и уровень капсулой (скидка — способ 1,
/// продавец — способ 1). Старая цена при скидке — под названием, зачёркнута от руки.
struct ListingCardView: View {
    let item: ListingCard
    /// Строка продавца под карточкой; на странице продавца она не нужна (все объявления — его).
    var seller = true

    var body: some View {
        let sale = item.status == "sold" ? nil : item.sale
        let tags = item.status == "sold" ? [] : item.boost?.tags ?? []
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topTrailing) {
                Color.clear
                    .aspectRatio(3.0 / 4.0, contentMode: .fit)
                    .overlay(FullPhoto(url: API.shared.media(item.photo)))   // фото целиком, без обрезки
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .zoomSource(item.id)     // из фото карточки «вырастает» объявление
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 5) {
                            if let km = item.kmText {
                                HStack(spacing: 3) {
                                    Image(systemName: "mappin").font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0x2A47C9))
                                    Text(km).font(.on(12, .bold)).foregroundStyle(Color(hex: 0x15171C))
                                }
                                .padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(.white))
                            }
                            if item.demo == true { DemoBadge() }
                            if let s = sale { SaleBadge(pct: s.pct) }
                            else if let d = item.drop, d > 0 { CardTag(text: "−\(Fmt.price(d))", fill: T.good, icon: "arrow.down") }   // 1.108.0
                            else if tags.isEmpty && item.goodPrice == true { CardTag(text: "Хорошая цена", fill: T.good) }
                            // 31.12: метки на фото из «Продвижения» («Есть гарантия», «С чеком»), как на сайте: первая тёмная, вторая светлая.
                            ForEach(Array(tags.enumerated()), id: \.offset) { i, t in
                                CardTag(text: t, fill: i == 0 ? T.ink : T.card, ink: i == 0 ? T.onInk : T.text)
                            }
                        }
                        .padding(8).padding(.trailing, 36)   // справа — сердечко
                    }
                    .overlay(alignment: .bottomLeading) { pricePill(sale).padding(8) }
                    .overlay(alignment: .bottomTrailing) {
                        if item.hasVideo == true {
                            Image(systemName: "play.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x2A47C9))
                                .frame(width: 32, height: 32).background(Circle().fill(.white).shadow(color: .black.opacity(0.2), radius: 4, y: 2))   // 26.12: виден на любом фото
                                .padding(8).accessibilityLabel("Есть видео")
                        }
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 17, style: .continuous)
                            .strokeBorder(item.boost?.frame == true ? T.accentFill : .clear, lineWidth: 2.5)
                    )
                    // Мягкий стиль: фото лежит во вдавленной рамке.
                    .padding(5)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
                FavButton(id: item.id, initial: item.isFav, size: 34, shadow: true)
                    .padding(10)
            }
            // Фото — первым: без этого в ряду одинаковой высоты VStack отдавал место пустому промежутку над продавцом,
            // а фото ужималось по высоте и становилось уже колонки — карточки «съезжали» влево (скриншот 17.12).
            .layoutPriority(1)
            VStack(alignment: .leading, spacing: 0) {
                Text([item.title, item.summary ?? ""].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.on(14.5, .semibold)).foregroundStyle(T.text).lineSpacing(1.5)
                    .lineLimit(2).multilineTextAlignment(.leading)
                    .padding(.bottom, 3)
                if let v = item.variants { CardVariantsRow(v: v).padding(.bottom, 3) }
                HStack(spacing: 8) {
                    if sale != nil, let p = item.price { OldPrice(text: Fmt.price(p), size: 13) }
                    Text([item.metro.flatMap { $0.isEmpty ? nil : "м. \($0)" } ?? item.city, Fmt.day(item.createdAt)].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.on(12.5)).foregroundStyle(T.muted).lineLimit(1)
                }
                if !seller && item.docOk == true { DocMark().padding(.top, 4) }
                // Продавец прижат к низу карточки: в ряду строки продавцов на одной линии (.card-seller, margin-top: auto).
                Spacer(minLength: 0)
                if seller, let s = item.seller { CardSellerView(s: s).padding(.top, 7) }
            }
            .padding(.horizontal, 6)
            .padding(.top, 9)
            .padding(.bottom, 6)
        }
        .padding(7)
        .frame(maxHeight: .infinity, alignment: .top)
        // Карточка — слегка приподнятая мягкая поверхность (в ленте тени тоньше, чтобы главными были фото).
        .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(T.raisedSm))
        .contentShape(Rectangle())
    }

    /// Цена на фото: тёмная капсула, со скидкой — коралловая, «Даром» — зелёная.
    private func pricePill(_ sale: Sale?) -> some View {
        let text = VariantText.price(sale?.price ?? item.price, unit: item.priceUnit, from: item.variants?.priceFrom == true)
        let free = sale == nil && item.price == 0
        return Text(text).font(.on(15, .heavy)).kerning(-0.15).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.8)
            .padding(.horizontal, 12).frame(height: 30)
            .background(Capsule().fill(sale != nil ? AnyShapeStyle(T.saleGradient) : free ? AnyShapeStyle(T.good) : AnyShapeStyle(Color(hex: 0x1C1B19).opacity(0.6))))
            .background(Capsule().fill(.ultraThinMaterial).opacity(sale == nil && !free ? 1 : 0))
    }
}

/// Метка на фото карточки: «Хорошая цена», «Есть гарантия».
struct CardTag: View {
    let text: String
    let fill: Color
    var icon: String? = nil
    var ink: Color = .white
    var body: some View {
        HStack(spacing: 3) {
            if let icon { Image(systemName: icon).font(.system(size: 10.5, weight: .heavy)) }
            Text(text).font(.on(12, .bold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(ink).padding(.horizontal, 9).frame(height: 24).background(Capsule().fill(fill))
    }
}

/// Продавец в карточке: аватар и имя (у магазина — значок витрины), ниже — оценка по отзывам (21.12, вместо уровня).
struct CardSellerView: View {
    let s: CardSeller
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Avatar(name: s.name, url: s.avatar, size: 20)
                Text(s.name).font(.on(12.5, .semibold)).foregroundStyle(T.text).lineLimit(1)
                if s.shop == true { Image(systemName: "storefront").font(.system(size: 11, weight: .semibold)).foregroundStyle(T.muted).accessibilityLabel("Магазин") }   // 1.108.0: галочку даёт только модератор
            }
            RatingLine(rating: s.rating, size: 12)
        }
        .accessibilityElement(children: .combine)
    }
}
