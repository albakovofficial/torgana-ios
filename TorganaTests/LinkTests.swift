import XCTest
@testable import Torgana

// Каждый адрес сайта ведёт в родной экран: ссылки, push, уведомления и Universal Links разбирает SiteLink.resolve.
// Неизвестный адрес — экран .unknown с кнопкой «Открыть на сайте».

final class LinkTests: XCTestCase {
    private func tab(_ t: Tab, _ stack: [Route] = [], list: String? = nil) -> SiteLink { .tab(t, stack, list: list) }

    func testTabs() {
        XCTAssertEqual(SiteLink.resolve("/"), tab(.home))
        XCTAssertEqual(SiteLink.resolve(""), tab(.home))
        XCTAssertEqual(SiteLink.resolve("/?tab=near"), .tab(.home, [], list: "near"))
        XCTAssertEqual(SiteLink.resolve("/favorites"), tab(.favorites))
        XCTAssertEqual(SiteLink.resolve("/new"), tab(.post))
        XCTAssertEqual(SiteLink.resolve("/messages"), tab(.messages))
        XCTAssertEqual(SiteLink.resolve("/messages/support"), tab(.messages, [.support]))
        XCTAssertEqual(SiteLink.resolve("/messages/support?t=12"), tab(.messages, [.supportQuestion(12)]))
        XCTAssertEqual(SiteLink.resolve("/messages/support?list=1"), tab(.messages, [.supportArchive]))
        XCTAssertEqual(SiteLink.resolve("/messages/support?new=1"), tab(.messages, [.supportNew(about: nil)]))
        XCTAssertEqual(SiteLink.resolve("/messages/support?about=l7"), tab(.messages, [.supportNew(about: "l7")]))
        XCTAssertEqual(SiteLink.resolve("/messages/42"), tab(.messages, [.chat(42)]))
        XCTAssertEqual(SiteLink.resolve("/messages/42#review"), tab(.messages, [.chat(42)]))
        XCTAssertEqual(SiteLink.resolve("/confirm"), tab(.home))
    }

    func testListingsAndSearch() {
        XCTAssertEqual(SiteLink.resolve("/l/123-velosiped-merida"), .push(.listing(123)))
        XCTAssertEqual(SiteLink.resolve("/l/7"), .push(.listing(7)))
        XCTAssertEqual(SiteLink.resolve("/edit/9"), .push(.edit(9)))
        XCTAssertEqual(SiteLink.resolve("/u/5"), .push(.user(5)))
        XCTAssertEqual(SiteLink.resolve("/search?q=велосипед&city=Казань"), .push(.search(SearchQuery(params: ["q": "велосипед", "city": "Казань"]))))
        var cars = SearchQuery()
        cars.category = "transport"
        cars.sub = "cars"
        XCTAssertEqual(SiteLink.resolve("/c/transport/cars"), .push(.search(cars)))
    }

    func testProfile() {
        XCTAssertEqual(SiteLink.resolve("/profile"), tab(.profile))
        XCTAssertEqual(SiteLink.resolve("/profile/listings"), tab(.profile))
        XCTAssertEqual(SiteLink.resolve("/profile?status=scheduled"), tab(.profile, list: "scheduled"))
        XCTAssertEqual(SiteLink.resolve("/profile?status=sold"), tab(.profile, list: "sold"))
        XCTAssertEqual(SiteLink.resolve("/profile/reputation"), tab(.profile, list: "reviews"), "старые ссылки — «Отзывы и сделки»")
        XCTAssertEqual(SiteLink.resolve("/profile/reviews"), tab(.profile, list: "reviews"))
        XCTAssertEqual(SiteLink.resolve("/profile/following"), tab(.profile, [.following]))
        XCTAssertEqual(SiteLink.resolve("/profile/stats/15?days=7"), tab(.profile, [.listingStats(15)]))
    }

    func testSettings() {
        XCTAssertEqual(SiteLink.resolve("/profile/settings"), tab(.profile, [.settings(.profile)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#sf"), tab(.profile, [.settings(.profile)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#s-acc"), tab(.profile, [.settings(.profile)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#sn"), tab(.profile, [.settings(.notify)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#sp"), tab(.profile, [.settings(.password)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#s-look"), tab(.profile, [.settings(.look)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#s-block"), tab(.profile, [.settings(.blocks)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#s-biz"), tab(.profile, [.settings(.status)]))
        XCTAssertEqual(SiteLink.resolve("/profile/settings#s-docs"), tab(.profile, [.settings(.docs)]))
    }

    func testBusiness() {
        XCTAssertEqual(SiteLink.resolve("/business"), tab(.profile, [.business(.hub)]))
        XCTAssertEqual(SiteLink.resolve("/profile/business"), tab(.profile, [.business(.hub)]))
        XCTAssertEqual(SiteLink.resolve("/profile/business/shop#sh-about"), tab(.profile, [.business(.hub), .business(.shop)]))
        XCTAssertEqual(SiteLink.resolve("/profile/business/stats?days=90"), tab(.profile, [.business(.hub), .business(.stats)]))
        XCTAssertEqual(SiteLink.resolve("/pay/abc-123"), tab(.profile, [.business(.hub), .business(.payments)]))
        XCTAssertEqual(SiteLink.resolve("/page/business"), tab(.profile, [.business(.hub)]))
    }

    func testPagesAndMail() {
        XCTAssertEqual(SiteLink.resolve("/page/help"), .push(.page("help")))
        XCTAssertEqual(SiteLink.resolve("/page/safety"), .push(.page("safety")))
        XCTAssertEqual(SiteLink.resolve("/page/rules#ads"), .push(.page("rules")))
        XCTAssertEqual(SiteLink.resolve("/login"), .login(register: false))
        XCTAssertEqual(SiteLink.resolve("/register?next=/new"), .login(register: true))
        XCTAssertEqual(SiteLink.resolve("/forgot"), .push(.forgot))
        XCTAssertEqual(SiteLink.resolve("/reset?token=abc"), .push(.reset(token: "abc")))
        XCTAssertEqual(SiteLink.resolve("/verify?token=t1"), .push(.mail(MailLink(kind: .verify, params: ["token": "t1"]))))
        XCTAssertEqual(SiteLink.resolve("/unsubscribe?t=x&k=digest"), .push(.mail(MailLink(kind: .unsubscribe, params: ["t": "x", "k": "digest"]))))
    }

    /// Все разделы сайта и модерации открываются экранами приложения.
    func testEverythingIsNative() {
        XCTAssertEqual(SiteLink.resolve("/admin"), .push(.admin(.hub)))
        XCTAssertEqual(SiteLink.resolve("/admin?status=users&f=blocked"), .push(.admin(.users(.blocked))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=biz"), .push(.admin(.users(.biz))))
        XCTAssertEqual(SiteLink.resolve("/admin/u/7"), .push(.admin(.user(7))))
        XCTAssertEqual(SiteLink.resolve("/admin/l/5"), .push(.admin(.listing(5))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=reports"), .push(.admin(.listings(.reports))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=sold"), .push(.admin(.listings(.sold))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=dash"), .push(.admin(.stats("dash"))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=chats&c=12"), .push(.admin(.chat(12))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=support"), .push(.admin(.support)))
        XCTAssertEqual(SiteLink.resolve("/admin?status=ads"), .push(.admin(.money("ads"))))
        XCTAssertEqual(SiteLink.resolve("/admin?status=backup"), .push(.admin(.backup)))
        XCTAssertEqual(SiteLink.resolve("/admin/device"), .push(.admin(.device)))
        XCTAssertEqual(SiteLink.resolve("/admin?status=news"), .push(.admin(.news)))
        XCTAssertEqual(SiteLink.resolve("/something/new"), .push(.unknown("/something/new")))
        let native = ["/", "/l/1", "/search", "/c/home", "/favorites", "/new", "/edit/1", "/messages", "/messages/1", "/messages/support", "/u/1",
                      "/profile", "/profile/listings", "/profile/reviews", "/profile/following", "/profile/stats/1", "/profile/settings",
                      "/profile/settings#sp", "/profile/business", "/profile/business/shop", "/profile/business/stats", "/business",
                      "/page/help", "/page/search", "/page/sell", "/page/safety", "/page/deals", "/page/support", "/page/rules", "/page/terms",
                      "/page/privacy", "/page/consent", "/page/contacts", "/login", "/register", "/forgot", "/reset?token=1", "/verify?token=1"]
        for p in native {
            if case .push(.unknown) = SiteLink.resolve(p) { XCTFail("\(p) не открывается в приложении") }
        }
    }

    func testUniversalLinkKeepsAnchor() {
        let base = URL(string: "https://torgana.ru")!
        XCTAssertEqual(Router.path(of: URL(string: "https://torgana.ru/profile/settings#sn")!, base: base), "/profile/settings#sn")
        XCTAssertEqual(Router.path(of: URL(string: "https://www.torgana.ru/l/5?from=tg")!, base: base), "/l/5?from=tg")
        XCTAssertEqual(Router.path(of: URL(string: "torgana://l/123")!, base: base), "/l/123")
        XCTAssertEqual(Router.path(of: URL(string: "https://torgana.ru")!, base: base), "/")
        XCTAssertNil(Router.path(of: URL(string: "https://evil.ru/l/1")!, base: base))
    }
}

final class ContentTests: XCTestCase {
    func testDocParser() {
        let html = """
        <p class="muted">Редакция от 27 ноября 2026 года.</p>
        <p>Вступление &laquo;Торганы&raquo; и <a href="/page/terms">соглашение</a>.</p>
        <h2>1. Общее</h2>
        <ul><li><strong>Сделка:</strong> между вами</li><li>Второе</li></ul>
        <h2>Запрещено размещать</h2>
        <ol class="rules-list"><li><strong>Оружие:</strong> и боеприпасы.<br><span class="muted">Основание: закон.</span></li></ol>
        <div class="req">
        <span>ИНН</span><b>123</b>
        </div>
        """
        let d = ParsedDoc(html: html)
        XCTAssertEqual(d.edition, "Редакция от 27 ноября 2026 года")
        XCTAssertEqual(d.sections.map(\.title), ["Общее", "Запрещено размещать"])
        guard case .para(let intro) = d.intro.first else { return XCTFail("нет вступления") }
        XCTAssertEqual(String(intro.characters), "Вступление «Торганы» и соглашение.")
        XCTAssertTrue(intro.runs.contains { $0.link?.path == "/page/terms" }, "ссылка на документ сохранилась")
        guard case .bullets(let items) = d.sections[0].blocks.first else { return XCTFail("нет списка") }
        XCTAssertEqual(items.map { String($0.characters) }, ["Сделка: между вами", "Второе"])
        guard case .bans(let bans) = d.sections[1].blocks.first else { return XCTFail("нет запрещённого") }
        XCTAssertEqual(bans, [ParsedDoc.Ban(name: "Оружие", text: "и боеприпасы", law: "Основание: закон.")])
        guard case .requisites(let rows) = d.sections[1].blocks.last else { return XCTFail("нет реквизитов") }
        XCTAssertEqual(rows.first?.0, "ИНН")
        XCTAssertEqual(rows.first.map { String($0.1.characters) }, "123")
    }

    func testReviewLine() {
        XCTAssertEqual(ReviewEta(median: 2 * 3600_000, place: 3, night: false).line, "Обычно проверяем примерно за 2 часа. В очереди перед вами: 2.")
        XCTAssertEqual(ReviewEta(median: nil, place: 1, night: true).line, "Ночью модераторы отдыхают — проверим утром. Вы первый в очереди.")
        XCTAssertEqual(ReviewEta.eta(12 * 60_000), "за 10 мин")
    }

    func testSourceSharesSumTo100() {
        let json = """
        {"listing": {"id": 1, "title": "Т", "status": "active"}, "period": 30, "totals": {"impressions": 300, "views": 30, "favs": 2},
         "prev": null, "today": {"day": "2026-12-06", "impressions": 1, "views": 1, "favs": 0}, "daily": [],
         "sources": {"search": 1, "home": 1, "category": 1, "external": 0, "other": 0, "ad": 0}, "favNow": 1, "tip": null}
        """
        let s = try? JSONDecoder().decode(ListingStats.self, from: Data(json.utf8))
        XCTAssertNotNil(s)
        let rows = StatSources(s?.sources ?? [:]).rows
        XCTAssertEqual(rows.map(\.share).reduce(0, +), 100)
        XCTAssertEqual(rows.map(\.key), ["search", "home", "category", "external"], "реклама и прочее — только если были")
        XCTAssertEqual(s?.fromList, 3)
    }

    /// 2.3: статистика магазина — те же показатели, что на сайте.
    func testShopStats() throws {
        let json = """
        {"period": 30, "totals": {"impressions": 200, "views": 30, "favs": 2}, "prev": {"impressions": 100, "views": 40, "favs": 2},
         "daily": [{"day": "2026-12-06", "impressions": 1, "views": 1, "favs": 0}], "sources": {"search": 20, "external": 10},
         "listings": [{"id": 1, "title": "Диван", "price": 100, "photo": null, "impressions": 200, "views": 30, "favs": 2, "listViews": 20}],
         "funnel": null, "active": 1, "favNow": 5}
        """
        let s = try JSONDecoder().decode(ShopStats.self, from: Data(json.utf8))
        XCTAssertEqual(StatSources(s.sources).ctr(of: s.totals.impressions), 10)
        XCTAssertEqual(StatSources.pct(12.54), "12,5"); XCTAssertEqual(StatSources.pct(12), "12")
        XCTAssertEqual(s.listings.first?.impressions, 200)
    }

    /// Набранная цена — с пробелами по тысячам, пустое поле остаётся пустым.
    func testTypedPrice() {
        XCTAssertEqual(Fmt.typed("89990"), "89\u{00A0}990"); XCTAssertEqual(Fmt.typed("1 250 000 ₽"), "1\u{00A0}250\u{00A0}000")
        XCTAssertEqual(Fmt.typed(""), ""); XCTAssertEqual(Fmt.typed("0"), "0")
    }

    func testMyListingDecodesSiteFields() throws {
        let json = """
        {"items": [{"id": 3, "title": "Диван", "status": "scheduled", "publishAt": 1765000000000, "review": null, "promo": null,
          "boost": [], "appealAt": null, "flags": "", "views": 4, "favCount": 0},
          {"id": 4, "title": "Стол", "status": "archived", "expiresAt": 1000}]}
        """
        let r = try JSONDecoder().decode(MyListings.self, from: Data(json.utf8))
        XCTAssertEqual(r.items.first?.myStatus, .scheduled)
        XCTAssertEqual(r.items.last?.archiveKind, .expired)
        XCTAssertTrue(r.items.last!.hasStats)
    }
}

/// Владелец, 2.01: «пишет это, но ничего не приходит» — вместо экрана с кодом приложение показывало ошибку.
final class DeviceCodeTests: XCTestCase {
    @MainActor func testModerationAsksForCodeInsteadOfError() {
        let n = Nav()
        n.tab = .profile
        n.paths[.profile] = [.admin(.hub), .admin(.settings)]
        n.askDevice()
        XCTAssertEqual(n.paths[.profile], [.admin(.device)])
        n.askDevice()
        XCTAssertEqual(n.paths[.profile], [.admin(.device)], "второй такой же ответ ничего не меняет")
        n.paths[.profile] = []
        n.askDevice()
        XCTAssertEqual(n.paths[.profile], [], "не в модерации — не мешаем")
    }
}
