import UIKit

/// Системное «Поделиться»: файл выгрузки, ссылка, текст.
@MainActor
enum ShareSheet {
    static func present(_ items: [Any]) {
        guard !items.isEmpty, let top = UIApplication.shared.topController else { return }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let popover = sheet.popoverPresentationController {
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1)
        }
        top.present(sheet, animated: true)
    }
}

extension UIApplication {
    var torganaWindow: UIWindow? {
        let windows = connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        return windows.first { $0.isKeyWindow } ?? windows.first
    }
    var topController: UIViewController? {
        var top = torganaWindow?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
