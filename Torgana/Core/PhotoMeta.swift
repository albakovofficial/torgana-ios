import UIKit
import ImageIO

/// Подсказки модератору по фото объявления (как photos.js сайта, 1.106.0):
/// camera — есть ли в снимке данные камеры (марка или модель): у снимков с телефона есть, у картинок из интернета и скриншотов — нет;
/// hash — отпечаток dHash (64 бита) для поиска повторов; white — доля почти белых точек по краям (каталожная съёмка).
enum PhotoMeta {
    static func camera(_ data: Data) -> Bool? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let make = tiff?[kCGImagePropertyTIFFMake] as? String ?? ""
        let model = tiff?[kCGImagePropertyTIFFModel] as? String ?? ""
        return !(make.isEmpty && model.isEmpty)
    }

    static func of(_ image: UIImage) -> (hash: String, white: Double)? {
        guard let g = pixels(image, 9, 8), let w = pixels(image, 48, 48) else { return nil }
        let luma = { (i: Int) -> Double in Double(g[i * 4]) * 0.299 + Double(g[i * 4 + 1]) * 0.587 + Double(g[i * 4 + 2]) * 0.114 }
        var bits = ""
        for y in 0..<8 { for x in 0..<8 { bits += luma(y * 9 + x) > luma(y * 9 + x + 1) ? "1" : "0" } }
        var hex = ""
        var i = bits.startIndex
        while i < bits.endIndex {
            let j = bits.index(i, offsetBy: 4)
            hex += String(Int(bits[i..<j], radix: 2) ?? 0, radix: 16)
            i = j
        }
        var edge = 0, white = 0
        for y in 0..<48 { for x in 0..<48 where !(y > 3 && y < 44 && x > 3 && x < 44) {
            let k = (y * 48 + x) * 4
            let r = Int(w[k]), gg = Int(w[k + 1]), b = Int(w[k + 2])
            edge += 1
            if min(r, gg, b) >= 228 && max(r, gg, b) - min(r, gg, b) <= 20 { white += 1 }
        } }
        return (hex, Double(white) / Double(max(edge, 1)))
    }

    /// RGBA-точки картинки, сжатой до w×h.
    private static func pixels(_ image: UIImage, _ w: Int, _ h: Int) -> [UInt8]? {
        guard let cg = image.cgImage else { return nil }
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let ok = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? buf : nil
    }
}
