import SwiftUI
import XCTest
@testable import Torgana

/// Фото «во всю рамку»: копия в памяти есть в одном размере, а в следующем — нет (ушли с экрана, пока грузилась крупная, и вернулись).
/// До 2.4 экран без конца переключался «есть фото — нет фото», и приложение замирало (нашёл снимок подачи с четырьмя фото, 29.12).
final class RemoteImageTests: XCTestCase {
    @MainActor
    func testPhotoCachedInOneSizeOnlyDoesNotFreeze() async throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("photo-\(UUID().uuidString).jpg")
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1600), format: format).image { c in UIColor.orange.setFill(); c.fill(CGRect(x: 0, y: 0, width: 2400, height: 1600)) }
        try XCTUnwrap(photo.jpegData(compressionQuality: 0.6)).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }

        let side: CGFloat = 240
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let small = RemoteImage.bucket(side * scene.screen.scale), big = RemoteImage.bucket(side * 1.5 * scene.screen.scale)
        XCTAssertLessThan(small, big, "размеры должны попасть в соседние ступени")
        let cached = await ImageCache.shared.load(file, px: small)
        XCTAssertNotNil(cached)
        XCTAssertNil(ImageCache.shared.cached(file, px: big))

        // Замерший главный поток тест сам не прервёт — за ним следит соседний.
        let done = Flag()
        Thread.detachNewThread { Thread.sleep(forTimeInterval: 40); if !done.isSet { fatalError("RemoteImage зациклился: главный поток занят 40 секунд") } }
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: RemoteImage(url: file).frame(width: side, height: side).clipped())
        window.isHidden = false
        for _ in 0..<100 where ImageCache.shared.cached(file, px: big) == nil { try await Task.sleep(for: .milliseconds(100)) }
        done.set()
        XCTAssertNotNil(ImageCache.shared.cached(file, px: big), "крупная копия догрузилась")
        window.isHidden = true
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var on = false
    var isSet: Bool { lock.withLock { on } }
    func set() { lock.withLock { on = true } }
}
