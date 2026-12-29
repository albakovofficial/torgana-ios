import LinkPresentation
import SwiftUI

// «Поделиться» и «Скопировать» (29.12, владелец: «сделай ссылку красивую»): название, цена с городом и адрес — отдельными
// строками, адрес последним. Раньше адрес и подпись уходили двумя кусками, и Telegram склеивал их в одну строку, адресом вперёд.
enum ShareText {
    /// «Щенок · девочка» / «120 000 ₽, Москва» / «https://torgana.ru/l/132»
    static func make(_ title: String, note: String? = nil, url: URL) -> String {
        [title, note ?? "", url.absoluteString].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Ссылка для системного «Поделиться»: сообщениям и буферу — текст с адресом, AirDrop и списку чтения — сам адрес;
/// сверху листа — фото и название.
final class SharedLink: NSObject, UIActivityItemSource {
    private let url: URL
    private let title: String
    private let text: String
    private let photo: UIImage?

    init(url: URL, title: String, note: String? = nil, photo: UIImage? = nil) {
        self.url = url
        self.title = title
        self.text = ShareText.make(title, note: note, url: url)
        self.photo = photo
    }

    func activityViewControllerPlaceholderItem(_ controller: UIActivityViewController) -> Any { text }

    func activityViewController(_ controller: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        type == .airDrop || type == .addToReadingList ? url : text
    }

    func activityViewController(_ controller: UIActivityViewController, subjectForActivityType type: UIActivity.ActivityType?) -> String { title }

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
    var note: String? = nil
    var photo: String? = nil
    var inMenu = false
    @ViewBuilder let label: Label
    @State private var picture: UIImage?

    var body: some View {
        Button {
            Task {
                if inMenu { try? await Task.sleep(nanoseconds: 400_000_000) }
                ShareSheet.present([SharedLink(url: url, title: title, note: note, photo: picture)])
            }
        } label: { label }
        .task(id: photo) { if let u = API.shared.media(photo) { picture = await ImageCache.shared.load(u, px: 240) } }
    }
}
