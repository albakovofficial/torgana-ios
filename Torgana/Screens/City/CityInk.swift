import UIKit

/// Наши краски и картинки поверх карты: цена, число, фото товара, «Вы здесь».
enum CityInk {
    static let lime = UIColor(hex: 0xB5EC3E)
    static let onLime = UIColor(hex: 0x14160D)
    /// Круг товара на светлой карте темнее: салатовый на ней теряется.
    static func ring(_ dark: Bool) -> UIColor { UIColor(hex: dark ? 0xB5EC3E : 0x5F9607) }

    static func draw(_ size: CGSize, _ body: (CGRect, CGContext) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 3
        f.opaque = false
        return UIGraphicsImageRenderer(size: size, format: f).image { body(CGRect(origin: .zero, size: size), $0.cgContext) }
    }

    /// Плашка; bright — салатовая (цена), иначе под тему карты.
    static func plate(_ text: String, dark: Bool, bright: Bool = false) -> UIImage {
        let font = UIFont(name: "Onest-Bold", size: 17) ?? .boldSystemFont(ofSize: 17)
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: bright ? onLime : dark ? .white : UIColor(hex: 0x15171C)])
        let w = ceil(s.size().width) + 24, h: CGFloat = 34
        return draw(CGSize(width: w, height: h)) { r, _ in
            let edge = UIBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 11)
            (bright ? lime : UIColor(hex: dark ? 0x17181C : 0xFFFFFF)).setFill()
            edge.fill()
            if !bright { UIColor(hex: dark ? 0x3A3C44 : 0xC6CBD6).setStroke(); edge.lineWidth = 1; edge.stroke() }
            s.draw(at: CGPoint(x: 12, y: (h - s.size().height) / 2))
        }
    }

    /// Кружок «здесь столько-то объявлений»; одно — просто точка.
    static func bunch(_ n: Int, dark: Bool) -> UIImage {
        let side: CGFloat = n == 1 ? 22 : n < 10 ? 36 : n < 100 ? 42 : 50
        return draw(CGSize(width: side, height: side)) { r, _ in
            UIColor(hex: dark ? 0x0F1013 : 0xFFFFFF).setFill(); UIBezierPath(ovalIn: r).fill()
            UIColor(hex: dark ? 0xB5EC3E : 0x9BDB25).setFill(); UIBezierPath(ovalIn: r.insetBy(dx: 2.5, dy: 2.5)).fill()
            guard n > 1 else { return }
            let s = NSAttributedString(string: String(n), attributes: [.font: UIFont(name: "Onest-Bold", size: 16) ?? .boldSystemFont(ofSize: 16), .foregroundColor: onLime]), z = s.size()
            s.draw(at: CGPoint(x: (side - z.width) / 2, y: (side - z.height) / 2))
        }
    }

    /// Цена, фото в тонкой рамке и ножка — стоит на месте товара.
    static func card(_ price: String, _ photo: UIImage?, dark: Bool) -> UIImage {
        let ratio = photo.map { min(1.25, max(0.75, $0.size.width / max(1, $0.size.height))) } ?? 0.85
        let h: CGFloat = ratio > 1 ? 124 : 146, w = h * ratio, plate = plate(price, dark: dark, bright: true)
        let full = CGSize(width: max(w + 6, plate.size.width), height: plate.size.height + 8 + h + 6 + 24)
        return draw(full) { r, _ in
            plate.draw(at: CGPoint(x: (r.width - plate.size.width) / 2, y: 0))
            let box = CGRect(x: (r.width - w) / 2, y: plate.size.height + 11, width: w, height: h)
            lime.setFill()
            UIRectFill(CGRect(x: r.midX - 1.5, y: box.maxY, width: 3, height: 27))
            UIBezierPath(roundedRect: box.insetBy(dx: -3, dy: -3), cornerRadius: 15).fill()
            UIBezierPath(roundedRect: box, cornerRadius: 12).addClip()
            UIColor(hex: dark ? 0x24262C : 0xE9ECF1).setFill()
            UIRectFill(box)
            guard let photo else { return }
            let k = max(w / photo.size.width, h / photo.size.height), s = CGSize(width: photo.size.width * k, height: photo.size.height * k)
            photo.draw(in: CGRect(x: box.midX - s.width / 2, y: box.midY - s.height / 2, width: s.width, height: s.height))
        }
    }

    /// «Вы здесь» над точкой; середина точки — на 10 точек выше низа картинки.
    static func person(_ words: String, dark: Bool) -> UIImage {
        let plate = plate(words, dark: dark), h = plate.size.height + 8 + 22
        return draw(CGSize(width: plate.size.width, height: h)) { r, _ in
            plate.draw(at: .zero)
            let c = CGRect(x: r.midX - 11, y: h - 22, width: 22, height: 22)
            UIColor(hex: dark ? 0x17181C : 0xFFFFFF).setFill(); UIBezierPath(ovalIn: c).fill()
            UIColor(hex: dark ? 0xFFFFFF : 0x15171C).setFill(); UIBezierPath(ovalIn: c.insetBy(dx: 3, dy: 3)).fill()
        }
    }
}
