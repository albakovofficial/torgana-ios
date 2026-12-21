import SwiftUI
import PhotosUI

// Шаг «Фото» подачи объявления (остальные шаги — EditorCategoryStep, EditorSpecsStep, EditorPriceStep, EditorReviewStep).
// Данные — в EditorModel, здесь только вид.

// MARK: - Шаг 1: фото
// Сетка — крупная обложка 2×2, справа и ниже маленькие ячейки; пустые ячейки тоже открывают галерею.
struct EditorPhotosStep: View {
    @ObservedObject var m: EditorModel
    @Binding var picked: [PhotosPickerItem]
    @Binding var gridW: CGFloat

    private typealias Photo = EditorModel.EditorPhoto
    private enum Slot { case photo(Photo), add, empty }

    var body: some View {
        let cell = max(0, (gridW - 16) / 3)
        var rest: [Slot] = m.photos.dropFirst().map { .photo($0) }
        if !m.photos.isEmpty && m.photos.count < m.photoLimit { rest.append(.add) }
        while rest.count < 5 { rest.append(.empty) }
        return VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    if let first = m.photos.first { thumb(first, cell * 2 + 8) } else { picker { Self.bigAdd(cell * 2 + 8) } }
                    VStack(spacing: 8) { slot(rest[0], cell); slot(rest[1], cell) }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(cell), spacing: 8), count: 3), alignment: .leading, spacing: 8) {
                    ForEach(Array(rest.dropFirst(2).enumerated()), id: \.offset) { _, sl in slot(sl, cell) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { gridW = $0 }
            EditorVideoBox(m: m)   // 1.3: видео в объявлении
            Text(m.photos.isEmpty ? (m.rules.map { "от \($0.minPhotos) до \(m.photoLimit) фото · первое — обложка" } ?? "до \(m.photoLimit) фото · первое — обложка") : "\(m.photos.count) из \(m.photoLimit) · обложку можно сменить долгим нажатием")
                .font(.on(13)).foregroundStyle(T.muted).multilineTextAlignment(.center)
            // 1.106.0: подсказка — свои фото (модератор видит, если похоже на фото из интернета).
            if m.rules != nil {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "camera.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(T.accent).padding(.top, 2)
                    (Text("Качественные фото").font(.on(13.5, .bold)) + Text(" — чёткие и светлые, лучше при дневном свете: товар целиком, детали, недостатки. Тёмные, размытые и чужие фото модератор не пропустит.").font(.on(13.5)))
                        .foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 14).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.accentSoft))
            }
        }
    }

    // Подпись кнопки галереи PhotosPicker собирается вне главного потока (@Sendable) — только из готовых значений.
    private func picker<L: View>(@ViewBuilder _ label: @escaping @Sendable () -> L) -> some View {
        PhotosPicker(selection: $picked, maxSelectionCount: max(1, m.photoLimit - m.photos.count), matching: .images, label: label)
    }

    private nonisolated static func bigAdd(_ size: CGFloat) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "camera").font(.system(size: 30, weight: .medium))
            Text("Добавить фото").font(.on(16, .bold))
        }
        .foregroundStyle(.white)
        .frame(width: size, height: size)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(T.accentFill))
    }

    @ViewBuilder private func slot(_ sl: Slot, _ size: CGFloat) -> some View {
        switch sl {
        case .photo(let p): thumb(p, size)
        case .add:
            picker {
                Image(systemName: "camera").font(.system(size: 22, weight: .medium)).foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.accentFill))
            }
        case .empty:
            if m.photos.count < m.photoLimit {
                picker {
                    Image(systemName: "plus").font(.system(size: 18, weight: .medium)).foregroundStyle(T.faint)
                        .frame(width: size, height: size)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.raised))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(T.line2, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                }
            } else { Color.clear.frame(width: size, height: size) }
        }
    }

    private func thumb(_ p: Photo, _ size: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: size > 150 ? 22 : 16, style: .continuous)
        let cover = m.photos.first?.id == p.id
        return ZStack(alignment: .topTrailing) {
            Group {
                if let img = p.image { Image(uiImage: img).resizable().scaledToFill() } else { RemoteImage(url: p.url) }
            }
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay {
                if p.file == nil && !p.failed { ProgressView().tint(.white).frame(width: size, height: size).background(.black.opacity(0.3)).clipShape(shape) }
                if p.failed {
                    // Не загрузилось — нажать, чтобы повторить (без сети повторится само, когда она появится).
                    Button { m.retry(p) } label: {
                        VStack(spacing: 4) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 18, weight: .bold))
                            if size > 90 { Text("Повторить").font(.on(12, .bold)) }
                        }
                        .foregroundStyle(.white).frame(width: size, height: size).background(T.danger.opacity(0.6)).clipShape(shape)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Фото не загрузилось. Повторить")
                }
            }
            .overlay(alignment: .bottomLeading) {
                if cover { Text("Обложка").font(.on(11, .bold)).foregroundStyle(.white).padding(.horizontal, 8).frame(height: 22).background(Capsule().fill(.black.opacity(0.55))).padding(8) }
            }
            .contentShape(.contextMenuPreview, shape)
            .contextMenu {
                if !cover { Button { m.makeCover(p) } label: { Label("Сделать обложкой", systemImage: "star") } }
                Button(role: .destructive) { m.remove(p) } label: { Label("Удалить", systemImage: "trash") }
            }
            Button { m.remove(p) } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                    .frame(width: 22, height: 22).background(Circle().fill(.black.opacity(0.6)))
            }
            .buttonStyle(.plain)
            .padding(5)
            .accessibilityLabel("Удалить фото")
        }
    }
}
