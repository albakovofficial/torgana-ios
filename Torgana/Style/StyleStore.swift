import SwiftUI

/// Что надето у человека — приходит вместе с ним (чат, объявление, профиль, отзывы). Нет ничего — поля нет.
struct PersonStyle: Codable, Hashable, Sendable {
    var ava: String?
    var frame: String?
    var cover: String?
    var name: String?
    private func some(_ v: String?) -> String? { v.flatMap { $0.isEmpty ? nil : $0 } }
    var avatarId: String? { some(ava).flatMap { SpriteSheet.avatars[$0] == nil ? nil : $0 } }
    var frameId: String? { some(frame).flatMap { FrameArt.named($0) == nil ? nil : $0 } }
    var coverId: String? { some(cover).flatMap { StyleCover.known($0) ? $0 : nil } }
    var nameId: String? { some(name).flatMap { ShinyName.palettes[$0] == nil ? nil : $0 } }
}

/// Полка наград другого человека.
struct Shelf: Codable, Hashable, Sendable { let got: [String]; let of: Int }

struct MyStyle: Codable, Hashable {
    struct Worn: Codable, Hashable { var ava = "", frame = "", cover = "", name = "", fx = "", wall = "", msg = "" }
    struct State: Codable, Hashable { let id: String; var n: Int; let of: Int; var at: Double? }
    struct Season: Codable, Hashable { let until: Double; let open: Bool }
    var worn: Worn
    var own: [String]
    var awards: [State]
    var fresh: [String]?
    var season: Season?
    /// Своя картинка магазина: в «Обложке профиля» — первой плиткой.
    var picture: String?
}

@MainActor
final class StyleStore: ObservableObject {
    static let shared = StyleStore()
    @Published private(set) var my: MyStyle?
    @Published private(set) var icon = ""
    @Published private(set) var failed = false
    /// Новая награда, с которой ещё не поздравили.
    @Published var party: Award?
    private var owner: Int?
    private var waiting: [Award] = []

    var worn: MyStyle.Worn { my?.worn ?? MyStyle.Worn() }
    /// Свой вид для аватарки, имени и обложки; пока не загрузилось — из профиля.
    var mine: PersonStyle? { my.map { PersonStyle(ava: $0.worn.ava, frame: $0.worn.frame, cover: $0.worn.cover, name: $0.worn.name) } ?? AppState.shared.me?.style }
    var states: [MyStyle.State] { my?.awards ?? Award.all.map { MyStyle.State(id: $0.id, n: 0, of: 1) } }
    var got: [MyStyle.State] { states.filter { $0.at != nil } }
    /// Ближайшая награда — та, где пройдена большая часть пути.
    var near: MyStyle.State? { states.filter { $0.at == nil }.max { Double($0.n) / Double($0.of) < Double($1.n) / Double($1.of) } }
    var seasonOpen: Bool { my?.season?.open == true }

    func state(_ id: String) -> MyStyle.State { states.first { $0.id == id } ?? MyStyle.State(id: id, n: 0, of: 1) }
    func has(_ x: StyleItem) -> Bool { x.how == .free || my?.own.contains(x.id) == true }
    func current(_ k: StyleKind) -> String {
        switch k { case .ava: worn.ava; case .frame: worn.frame; case .cover: worn.cover; case .name: worn.name; case .fx: worn.fx.isEmpty ? "confetti" : worn.fx; case .wall: worn.wall; case .msg: worn.msg; case .icon: icon; case .st: "" }
    }
    func on(_ x: StyleItem) -> Bool { x.kind != .st && current(x.kind) == x.item }

    func load() async {
        guard let me = AppState.shared.me else { my = nil; owner = nil; return }
        if owner != me.id { my = nil; waiting = []; owner = me.id }
        icon = AppIcons.current
        do {
            let r: MyStyle = try await API.shared.get("/api/my/style")
            guard owner == AppState.shared.me?.id else { return }
            failed = false; take(r)
            #if DEBUG
            if let p = UserDefaults.standard.string(forKey: "party") { party = Award.of(p) }   // снимок CI
            #endif
        } catch { failed = my == nil }
    }
    private func take(_ r: MyStyle) {
        if my != r { my = r }
        let news = (r.fresh ?? []).compactMap(Award.of)
        guard !news.isEmpty, party == nil, waiting.isEmpty else { return }
        waiting = Array(news.dropFirst()); party = news.first
        Task { _ = try? await API.shared.post("/api/my/style/seen") }
    }
    func partyDone() {
        party = nil
        guard !waiting.isEmpty else { return }
        let next = waiting.removeFirst()
        Task { try? await Task.sleep(nanoseconds: 350_000_000); party = next }
    }

    /// Надеть или снять: видно сразу, сервер подтверждает; отказал — возвращаем как было.
    func wear(_ kind: StyleKind, _ id: String, quiet: Bool = false) {
        if kind == .icon { AppIcons.set(id) { ok in if ok { self.icon = id } }; return }
        guard var next = my, kind != .st else { return }
        let was = next, value = id == kind.base ? "" : id
        switch kind { case .ava: next.worn.ava = value; case .frame: next.worn.frame = value; case .cover: next.worn.cover = value; case .name: next.worn.name = value; case .fx: next.worn.fx = value; case .wall: next.worn.wall = value; case .msg: next.worn.msg = value; case .icon, .st: return }
        withAnimation(.easeOut(duration: 0.25)) { my = next }
        Haptic.select()
        if !quiet { AppState.shared.show(value.isEmpty ? (kind == .cover && next.picture != nil ? "Обложка: своя картинка" : "Вернули обычный вид") : "\(kind.one): «\(StyleItem.of(kind, id).title)»") }
        Task {
            do { let r: MyStyle = try await API.shared.post("/api/my/style", [kind.rawValue: value]); take(r) } catch { my = was; AppState.shared.fail(error) }
        }
    }
    func bare() {
        guard let was = my else { return }
        var next = was; next.worn = MyStyle.Worn(); my = next
        if !icon.isEmpty { AppIcons.set("") { ok in if ok { self.icon = "" } } }
        Task {
            do {
                let empty = Dictionary(uniqueKeysWithValues: [StyleKind.ava, .frame, .cover, .name, .fx, .wall, .msg].map { ($0.rawValue, "") })
                let r: MyStyle = try await API.shared.post("/api/my/style", empty); take(r); AppState.shared.show("Обычный вид")
            } catch { my = was; AppState.shared.fail(error) }
        }
    }
}

/// Иконка приложения на экране iPhone: хранится в самом телефоне.
@MainActor
enum AppIcons {
    static let names = ["cobalt": "AppIconCobalt", "night": "AppIconNight", "gold": "AppIconGold", "sunset": "AppIconSunset", "winter": "AppIconWinter"]
    static var current: String { UIApplication.shared.alternateIconName.flatMap { n in names.first { $0.value == n }?.key } ?? "" }
    static func set(_ id: String, done: @escaping @MainActor (Bool) -> Void) {
        guard UIApplication.shared.supportsAlternateIcons else { return done(false) }
        Task {
            do { try await UIApplication.shared.setAlternateIconName(names[id]); done(true) } catch { AppState.shared.show("Не получилось сменить иконку", bad: true); done(false) }
        }
    }
}
