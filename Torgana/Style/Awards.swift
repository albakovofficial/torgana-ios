import SwiftUI

// Полка наград: кубки стоят на полках, непройденное — серое. Кубок в карточке награды поворачивают пальцем.
struct CupImage: View {
    let id: String
    var off = false
    var body: some View {
        StyleImage(name: "cup-\(id)", fill: false).saturation(off ? 0 : 1).opacity(off ? 0.38 : 1)
    }
}

struct Plank: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(LinearGradient(colors: [.dyn(0xFFFFFF, 0x4A4D57), .dyn(0xD3D8E3, 0x30323A)], startPoint: .top, endPoint: .bottom))
            .frame(height: 11).shadow(color: .black.opacity(0.16), radius: 6, y: 6)
    }
}

/// Карточка «Полка наград» в профиле: последние четыре кубка.
struct ShelfCard: View {
    let got: [String]
    let of: Int
    var action: (() -> Void)? = nil
    var body: some View {
        Button { action?() } label: {
            VStack(spacing: 0) {
                HStack {
                    Text("Полка наград").font(.on(18, .heavy)).foregroundStyle(T.text)
                    Spacer()
                    if of > 0 { Text("\(got.count) из \(of)").font(.on(14, .bold)).foregroundStyle(T.accent) }   // ещё грузится — без числа
                }
                .padding(.bottom, 8)
                HStack(spacing: 0) {
                    if got.isEmpty {
                        ForEach(["start", "ribbon", "mount", "compass"], id: \.self) { CupImage(id: $0, off: true).frame(maxWidth: .infinity).frame(height: 98) }
                    } else {
                        ForEach(0..<4, id: \.self) { i in
                            let last = Array(got.suffix(4))
                            Group { if i < last.count { CupImage(id: last[i]) } else { Color.clear } }.frame(maxWidth: .infinity).frame(height: 98)
                        }
                    }
                }
                .padding(.bottom, -7)
                Plank()
            }
            .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 20)
            .background(T.cover, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle()).allowsHitTesting(action != nil)
        .accessibilityElement(children: .ignore).accessibilityLabel("Полка наград: \(got.count) из \(of)")
    }
}

/// Вкладка «Награды».
struct AwardsTab: View {
    @ObservedObject private var store = StyleStore.shared
    @Binding var open: Award?
    @State private var show = "all"

    var body: some View {
        let list = store.states.filter { show == "all" || (show == "got") == ($0.at != nil) }
        VStack(alignment: .leading, spacing: 16) {
            summary
            HStack(spacing: 8) {
                chip("all", "Все \(store.states.count)"); chip("got", "Получены \(store.got.count)"); chip("left", "Впереди \(store.states.count - store.got.count)")
            }
            VStack(spacing: 0) {
                if list.isEmpty { Text(show == "got" ? "Первый кубок — за первое объявление" : "Все награды получены").font(.on(15)).foregroundStyle(T.muted).frame(maxWidth: .infinity).padding(24) }
                ForEach(Array(stride(from: 0, to: list.count, by: 3)), id: \.self) { i in row(Array(list[i..<min(i + 3, list.count)])) }
            }
            .padding(.horizontal, 12).padding(.top, 18).padding(.bottom, 4)
            .background(T.cover, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private var summary: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text("\(store.got.count) из \(store.states.count)").font(.on(28, .heavy)).foregroundStyle(T.text)
                if let n = store.near, let a = Award.of(n.id) {
                    Text("Ближе всего — «\(a.title)»").font(.on(14)).foregroundStyle(T.muted).padding(.top, 3).padding(.bottom, 11)
                    Track(part: Double(n.n) / Double(n.of))
                } else { Text("Собраны все награды").font(.on(14)).foregroundStyle(T.muted).padding(.top, 3) }
            }
            Spacer(minLength: 0)
            if let n = store.near, let a = Award.of(n.id) { Button { open = a } label: { CupImage(id: n.id).frame(width: 88, height: 104) }.buttonStyle(PressStyle()).accessibilityLabel(a.title) }
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
    private func chip(_ k: String, _ t: String) -> some View {
        Button { show = k; Haptic.select() } label: {
            Text(t).font(.on(14, .semibold)).foregroundStyle(show == k ? .white : T.text).lineLimit(1).padding(.horizontal, 15).frame(height: 40)
                .background(Capsule().fill(show == k ? AnyShapeStyle(T.accentFill) : AnyShapeStyle(T.raisedSm)))
        }
        .buttonStyle(.plain).accessibilityAddTraits(show == k ? .isSelected : [])
    }
    private func row(_ r: [MyStyle.State]) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) { ForEach(0..<3, id: \.self) { i in cell(i < r.count ? r[i] : nil) { s, _ in CupImage(id: s.id, off: s.at == nil).frame(height: 108) } } }.padding(.bottom, -8)
            Plank()
            HStack(alignment: .top, spacing: 8) {
                ForEach(0..<3, id: \.self) { i in
                    cell(i < r.count ? r[i] : nil) { s, a in
                        VStack(spacing: 4) {
                            Text(a.title).font(.on(13, .bold)).foregroundStyle(T.text).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
                            if s.at != nil { Text("Получено").font(.on(12.5, .semibold)).foregroundStyle(T.good) }
                            else { Track(part: Double(s.n) / Double(s.of)).padding(.horizontal, 8); Text("\(s.n) из \(s.of)\(a.unit.isEmpty ? "" : " " + a.unit)").font(.on(12.5, .semibold)).foregroundStyle(T.muted) }
                        }
                    }
                }
            }
            .padding(.top, 12).padding(.bottom, 20)
        }
    }
    private func cell<C: View>(_ s: MyStyle.State?, @ViewBuilder _ c: (MyStyle.State, Award) -> C) -> some View {
        Group { if let s, let a = Award.of(s.id) { Button { open = a } label: { c(s, a).frame(maxWidth: .infinity).contentShape(Rectangle()) }.buttonStyle(PressStyle()).accessibilityLabel("\(a.title), \(s.at != nil ? "получено" : "\(s.n) из \(s.of)")") } else { Color.clear.frame(height: 1) } }.frame(maxWidth: .infinity)
    }
}

/// Полоска пути к награде.
struct Track: View {
    let part: Double
    var body: some View {
        Capsule().fill(T.sunken).frame(height: 6)
            .overlay(alignment: .leading) { GeometryReader { g in Capsule().fill(T.accentFill).frame(width: max(part > 0 ? 6 : 0, g.size.width * min(1, part))) } }
            .accessibilityHidden(true)
    }
}

/// Кубок, который поворачивают пальцем; при открытии делает оборот.
struct SpinningCup: View {
    let id: String
    var off = false
    @State private var turn = 0.0
    @State private var held = 0.0
    var body: some View {
        Sprite(sheet: .cup(id), playing: false, index: Int((turn + held).rounded()), entrance: true)
            .frame(width: 208, height: 260).saturation(off ? 0 : 1).opacity(off ? 0.5 : 1)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 4).onChanged { held = $0.translation.width / 8 }.onEnded { _ in turn += held; held = 0 })
            .accessibilityHidden(true)
    }
}

/// Награда: кубок, за что дают, путь и подарки.
struct AwardSheet: View {
    let award: Award
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let s = store.state(award.id), got = s.at != nil
        ScrollView {
            VStack(spacing: 0) {
                SpinningCup(id: award.id, off: !got).padding(.top, 14)
                Text(award.title).font(.on(24, .heavy)).foregroundStyle(T.text)
                Text(award.how).font(.on(15.5)).foregroundStyle(T.muted).multilineTextAlignment(.center).padding(.top, 5)
                if got { Text("Получено \(Fmt.date(s.at))").font(.on(14)).foregroundStyle(T.muted).padding(.top, 4) }
                else { Track(part: Double(s.n) / Double(s.of)).padding(.top, 14); Text("\(s.n) из \(s.of)\(award.unit.isEmpty ? "" : " " + award.unit)").font(.on(14)).foregroundStyle(T.muted).padding(.top, 7) }
                VStack(spacing: 10) { ForEach(StyleItem.gifts(award.id)) { x in GiftRow(item: x) { dismiss(); nav.push(.tryOn(x.kind, x.item)) } } }.padding(.top, 16)
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.fraction(0.82), .large]).presentationDragIndicator(.visible)
    }
}

/// Подарок за награду: рисунок, что это и кнопка.
struct GiftRow: View {
    let item: StyleItem
    let tryOn: () -> Void
    @ObservedObject private var store = StyleStore.shared
    var body: some View {
        HStack(spacing: 14) {
            StylePreview(item: item, size: 56).frame(width: 72, height: 72).background(item.tint.color).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 1) { Text(item.kind.one).font(.on(13)).foregroundStyle(T.muted); Text(item.title).font(.on(15, .bold)).foregroundStyle(T.text) }
            Spacer(minLength: 4)
            if store.has(item) {
                let on = store.on(item)
                Button(on ? "Снять" : item.kind.verb) { store.wear(item.kind, on ? item.kind.base : item.item, quiet: true) }.buttonStyle(TButton(kind: on ? .soft : .tint, height: 40, full: false))
            } else { Button("Примерить", action: tryOn).buttonStyle(TButton(kind: .soft, height: 40, full: false)) }
        }
        .padding(.leading, 9).padding(.trailing, 12).padding(.vertical, 9)
        .background(T.raisedSm, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Поздравление с новой наградой — поверх всего приложения.
struct AwardParty: View {
    @ObservedObject private var store = StyleStore.shared
    @State private var pop = false
    var body: some View {
        if let a = store.party {
            ZStack {
                T.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 0) {
                        SpinningCup(id: a.id).scaleEffect(pop ? 1 : 0.2).opacity(pop ? 1 : 0).padding(.top, 60)
                        Text("\(a.title)!").font(.on(30, .heavy)).foregroundStyle(T.text).multilineTextAlignment(.center)
                        Text("Кубок уже на полке, а это подарки").font(.on(16.5)).foregroundStyle(T.muted).padding(.top, 8)
                        VStack(spacing: 10) { ForEach(StyleItem.gifts(a.id)) { x in GiftRow(item: x) {} } }.padding(.top, 20)
                        Button("Отлично") { withAnimation(.easeOut(duration: 0.2)) { store.partyDone() } }.buttonStyle(TButton(kind: .accent)).padding(.top, 18)
                    }
                    .padding(.horizontal, 24).padding(.bottom, 30)
                }
                DealEffect(art: .confetti).ignoresSafeArea()
            }
            .id(a.id).transition(.opacity)
            .onAppear { Haptic.success(); withAnimation(.spring(response: 0.6, dampingFraction: 0.6).delay(0.1)) { pop = true } }
            .onDisappear { pop = false }
            .accessibilityAddTraits(.isModal)
        }
    }
}

/// Плитки «Достижения» и «Коллекция» в профиле.
struct StyleTile: View {
    let icon: String
    let colors: [UInt32]
    let title: String
    let to: StyleTab
    @EnvironmentObject private var nav: Nav
    @ObservedObject private var store = StyleStore.shared
    static var awards: StyleTile { StyleTile(icon: "trophy.fill", colors: [0xF6C453, 0xE08A1E], title: "Достижения", to: .win) }
    static var collection: StyleTile { StyleTile(icon: "wand.and.stars", colors: [0x9A8CF2, 0x6A55DE], title: "Коллекция", to: .col) }

    var body: some View {
        let near = store.near
        Button { nav.push(.style(to)) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white).frame(width: 40, height: 40)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(LinearGradient(colors: colors.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)))
                    Spacer(minLength: 0)
                    if to == .win, store.my != nil { Text("\(store.got.count) из \(store.states.count)").font(.on(17, .heavy)).foregroundStyle(T.accent) }
                }
                Spacer(minLength: 12)
                Text(title).font(.on(16, .bold)).foregroundStyle(T.text)
                Text(to == .col ? "Аватарки, рамки, обложки, стикеры" : near.flatMap { Award.of($0.id)?.title } ?? "Все награды получены").font(.on(13)).foregroundStyle(T.muted).multilineTextAlignment(.leading).lineLimit(2)
                if to == .win, let near { Track(part: Double(near.n) / Double(near.of)).padding(.top, 9) }
            }
            .padding(14).frame(maxWidth: .infinity, minHeight: 148, alignment: .leading)
            .background(T.raised, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(PressStyle())
    }
}
