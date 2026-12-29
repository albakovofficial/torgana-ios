import LinkPresentation
import SwiftUI

/// Ссылка для системного «Поделиться» (29.12, владелец: «чтоб просто ссылка была тут и все»): уходит один адрес, без названия
/// и цены — их показывает карточка ссылки. Название и фото здесь — только для верха самого листа.
final class SharedLink: NSObject, UIActivityItemSource {
    private let url: URL
    private let title: String
    private let photo: UIImage?

    init(url: URL, title: String, photo: UIImage? = nil) {
        self.url = url
        self.title = title
        self.photo = photo
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { url }

    /// «Скопировать» — адрес строкой: вставится в любое поле.
    func activityViewController(_ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        type == .copyToPasteboard ? url.absoluteString : url
    }

    func activityViewControllerLinkMetadata(_ controller: UIActivityViewController) -> LPLinkMetadata? {
        let m = LPLinkMetadata()
        m.originalURL = url
        m.url = url
        m.title = title
        if let photo { m.imageProvider = NSItemProvider(object: photo); m.iconProvider = NSItemProvider(object: photo) }
        return m
    }
}

/// Кнопка «Поделиться» ссылкой. inMenu — пункт меню: лист показываем, когда меню уже закрылось.
struct ShareButton<Label: View>: View {
    let url: URL
    let title: String
    var photo: String? = nil
    var inMenu = false
    @ViewBuilder let label: Label
    @State private var picture: UIImage?

    var body: some View {
        Button {
            Task {
                if inMenu { try? await Task.sleep(nanoseconds: 400_000_000) }
                ShareSheet.present([SharedLink(url: url, title: title, photo: picture)])
            }
        } label: { label }
        .task(id: photo) { if let u = API.shared.media(photo) { picture = await ImageCache.shared.load(u, px: 240) } }
    }
}
