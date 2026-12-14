import Foundation

/// Ждать работу не дольше seconds: если она не закончилась, продолжаем без неё (сама она доработает позже).
/// Нужна там, где система может не ответить никогда: хранилище кук WKWebView, пока ни одной страницы сайта ещё
/// не открывали (например, приложение запустили ссылкой из письма), — тогда «Входим…» висело без конца.
@MainActor
func atMost<T>(_ seconds: Double, _ work: @escaping @MainActor () async -> T) async -> T? {
    final class Once { var done = false }
    let once = Once()
    return await withCheckedContinuation { (k: CheckedContinuation<T?, Never>) in
        Task { @MainActor in
            let v = await work()
            if !once.done { once.done = true; k.resume(returning: v) }
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(seconds))
            if !once.done { once.done = true; k.resume(returning: nil) }
        }
    }
}
