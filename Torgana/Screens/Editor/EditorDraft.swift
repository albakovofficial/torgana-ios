import Foundation

/// Черновик нового объявления на этом iPhone: что заполнено и какие фото уже загружены на сервер.
/// Приложение выгрузили посреди подачи — откроете «+», и всё на месте (как черновики Авито). Свой у каждого аккаунта;
/// после отправки или «Подать ещё» — удаляется. Фото, не успевшие загрузиться, в черновик не попадают.
struct EditorDraft: Codable, Equatable {
    struct Photo: Codable, Equatable { let file: String; let url: String? }
    var photos: [Photo] = []
    var category = "", sub = "", title = "", text = "", price = "", priceUnit = "", condition = "", city = ""
    var attrs: [String: String] = [:]
    var delivery = false, bargain = true, exchange = false
    var step = 0
    /// Цвета и размеры (1.70.0). Необязательное: черновики прежних версий без этого поля тоже читаются.
    var variants: VariantDraft?

    var isEmpty: Bool { photos.isEmpty && category.isEmpty && title.isEmpty && text.isEmpty && price.isEmpty }
}

@MainActor
enum EditorDrafts {
    private static var key: String? { AppState.shared.session.map { "editor.draft.\($0)" } }

    static func load() -> EditorDraft? {
        guard let key, let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(EditorDraft.self, from: data)
    }

    static func save(_ d: EditorDraft) {
        guard let key else { return }
        if d.isEmpty { UserDefaults.standard.removeObject(forKey: key) }
        else if let data = try? JSONEncoder().encode(d) { UserDefaults.standard.set(data, forKey: key) }
    }

    static func clear() { if let key { UserDefaults.standard.removeObject(forKey: key) } }
}

extension EditorModel {
    /// Текущее состояние формы — для черновика (EditorView сохраняет его при каждом изменении).
    var draft: EditorDraft {
        EditorDraft(photos: photos.compactMap { p in p.file.map { EditorDraft.Photo(file: $0, url: p.url?.absoluteString) } },
                    category: category, sub: sub, title: title, text: text, price: price, priceUnit: priceUnit,
                    condition: condition, city: city, attrs: attrs, delivery: delivery, bargain: bargain, exchange: exchange, step: step,
                    variants: variants.on ? variants : nil)
    }

    /// Вернуть черновик в форму (новое объявление, форма пустая).
    func restore(_ d: EditorDraft) {
        photos = d.photos.map { EditorPhoto(image: nil, url: $0.url.flatMap(URL.init(string:)), file: $0.file) }
        category = d.category; sub = d.sub; title = d.title; text = d.text; price = d.price; priceUnit = d.priceUnit
        condition = d.condition; city = d.city.isEmpty ? city : d.city; attrs = d.attrs
        delivery = d.delivery; bargain = d.bargain; exchange = d.exchange
        variants = d.variants ?? VariantDraft()
        jumpTo(step: d.step)
    }
}
