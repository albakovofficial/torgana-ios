import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Поле ответа внизу переписки модератора.
struct AdminComposer: View {
    @Binding var text: String
    let placeholder: String
    var sending = false
    var busy = false                                        // вложение загружается
    var onPhotos: (([PhotosPickerItem]) -> Void)? = nil     // есть — слева «+»: фото и файл
    var onFile: ((URL) -> Void)? = nil
    let send: () async -> Void
    @FocusState private var focused: Bool
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var photoPicker = false
    @State private var filePicker = false

    private var empty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if onPhotos != nil {
                Menu {
                    Button { photoPicker = true } label: { Label("Фото", systemImage: "photo.on.rectangle.angled") }
                    Button { filePicker = true } label: { Label("Файл", systemImage: "doc") }
                } label: {
                    Image(systemName: "plus").font(.system(size: 20, weight: .medium)).foregroundStyle(T.text2)
                        .frame(width: 46, height: 46).background(Circle().fill(T.sunken))
                }
                .disabled(busy).opacity(busy ? 0.4 : 1)
                .accessibilityLabel("Прикрепить фото или файл")
            }
            TextField(placeholder, text: $text, axis: .vertical).lineLimit(1...6).focused($focused)
                .font(.on(16)).padding(.horizontal, 16).padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.sunken))
            Button { Task { await send() } } label: {
                Group { if sending { ProgressView().tint(.white) } else { Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold)) } }
                    .foregroundStyle(.white).frame(width: 46, height: 46).background(Circle().fill(T.grad))
            }
            .buttonStyle(.plain).disabled(sending || busy || empty)
            .accessibilityLabel("Отправить")
        }
        .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 10)
        .background(T.bg)
        .photosPicker(isPresented: $photoPicker, selection: $photoItems, maxSelectionCount: 10, selectionBehavior: .ordered, matching: .images)
        .onChange(of: photoItems) { _, items in if !items.isEmpty { onPhotos?(items); photoItems = [] } }
        .fileImporter(isPresented: $filePicker, allowedContentTypes: Uploader.fileTypes) { r in if case .success(let url) = r { onFile?(url) } }
    }
}
