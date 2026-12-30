import PhotosUI
import SwiftUI
import XCTest
@testable import Torgana

/// Фото «во всю рамку»: копия в памяти есть в одном размере, а в следующем — нет (ушли с экрана, пока грузилась крупная, и вернулись).
/// До 2.3 экран без конца переключался «есть фото — нет фото», и приложение замирало (нашёл снимок подачи с четырьмя фото, 29.12).
final class RemoteImageTests: XCTestCase {
    /// Файл с фото, у которого в памяти только уменьшенная копия — под рамку side.
    @MainActor
    private func photo(side: CGFloat, scale: CGFloat) async throws -> URL {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("photo-\(UUID().uuidString).jpg")
        let size = CGSize(width: 1600, height: 2400), format = UIGraphicsImageRendererFormat(); format.scale = 1
        let img = UIGraphicsImageRenderer(size: size, format: format).image { c in UIColor.orange.setFill(); c.fill(CGRect(origin: .zero, size: size)) }
        try XCTUnwrap(img.jpegData(compressionQuality: 0.6)).write(to: file)
        addTeardownBlock { try? FileManager.default.removeItem(at: file) }
        let small = RemoteImage.bucket(side * scale), big = RemoteImage.bucket(side * 1.5 * scale)
        XCTAssertLessThan(small, big, "размеры должны попасть в соседние ступени")
        _ = await ImageCache.shared.load(file, px: small)
        XCTAssertNotNil(ImageCache.shared.cached(file, px: small)); XCTAssertNil(ImageCache.shared.cached(file, px: big))
        return file
    }

    /// Шаг «Фото» подачи с четырьмя фото черновика — на нём зависание и нашлось.
    @MainActor
    func testPhotosCachedInOneSizeOnlyDoNotFreeze() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let scale = scene.screen.scale, cell = (scene.screen.bounds.width - 40 - 16) / 3
        var files: [URL] = []
        for side in [cell * 2 + 8, cell, cell, cell] { files.append(try await photo(side: side, scale: scale)) }
        let m = EditorModel(editId: nil)
        m.photos = files.map { .init(image: nil, url: $0, file: $0.lastPathComponent) }
        // Замерший главный поток тест сам не прервёт — за ним следит соседний.
        let done = Flag()
        Thread.detachNewThread { Thread.sleep(forTimeInterval: 60); if !done.isSet { fatalError("Фото зациклились: главный поток занят минуту") } }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Step(m: m).environmentObject(AppState.shared).environmentObject(Nav.shared))
        window.isHidden = false
        let big = RemoteImage.bucket((cell * 2 + 8) * 1.5 * scale)
        for _ in 0..<100 where ImageCache.shared.cached(files[0], px: big) == nil { try await Task.sleep(for: .milliseconds(100)) }
        done.set()
        XCTAssertNotNil(ImageCache.shared.cached(files[0], px: big), "крупная копия догрузилась")
        window.isHidden = true
    }

    private struct Step: View {
        @ObservedObject var m: EditorModel
        @State private var picked: [PhotosPickerItem] = []
        @State private var gridW: CGFloat = 0
        var body: some View {
            NavigationStack { ScrollView { VStack(alignment: .leading, spacing: 0) { EditorPhotosStep(m: m, picked: $picked, gridW: $gridW) }.padding(.horizontal, 20) } }
        }
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var on = false
    var isSet: Bool { lock.withLock { on } }
    func set() { lock.withLock { on = true } }
}
