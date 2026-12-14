import SwiftUI

// Объёмные цветные значки (холст «Торгана — меню и код из письма», версия 3; на сайте — .ic3d в app.css).
// Плитка с градиентом сверху-слева вниз-вправо, блик и мягкая нейтральная тень (цветных теней нет); значок — белый.

struct Icon3D: View {
    let symbol: String
    let colors: (UInt32, UInt32)
    var size: CGFloat = 40
    /// Серая плитка с замком (чего нет в тарифе).
    var locked = false

    var body: some View {
        let top = locked ? Color.dyn(0xC9CFDA, 0x4A5163) : Color(hex: colors.0)
        let bottom = locked ? Color.dyn(0x9AA3B5, 0x343A4A) : Color(hex: colors.1)
        let r = size * 0.3
        ZStack {
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .fill(LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0)], startPoint: .top, endPoint: .center))
                .padding(size * 0.06)
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .black.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            Image(systemName: symbol).symbolVariant(.fill).font(.system(size: size * 0.44, weight: .semibold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.22), radius: 1.5, y: 1.5)
        }
        .frame(width: size, height: size)
        .shadow(color: Color.black.opacity(locked ? 0.08 : 0.14), radius: size * 0.16, y: size * 0.12)
        .overlay(alignment: .bottomTrailing) {
            if locked {
                Image(systemName: "lock.fill").font(.system(size: size * 0.24, weight: .bold)).foregroundStyle(T.muted)
                    .frame(width: size * 0.42, height: size * 0.42).background(Circle().fill(T.card))
                    .offset(x: size * 0.12, y: size * 0.12)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Цвета категорий — те же, что .c-<категория> на сайте.
extension CatIcon {
    static func colors(_ id: String) -> (UInt32, UInt32) {
        switch id {
        case "transport": return (0x6AA8FF, 0x2F5BFF)
        case "realty": return (0x5FE39A, 0x14A34A)
        case "jobs": return (0xFFC45C, 0xFF7A1A)
        case "services": return (0xB79CFF, 0x7C3AED)
        case "electronics": return (0x8F9BFF, 0x4338CA)
        case "personal": return (0xFF9C8F, 0xF0453A)
        case "home": return (0x5EE0CF, 0x0E9F8E)
        case "hobby": return (0xFFB36B, 0xF2711C)
        case "collectibles": return (0xFFD96B, 0xD99A0B)
        case "animals": return (0xFF9CC0, 0xE5487F)
        default: return (0x9FB1CC, 0x4B5B78)
        }
    }

    static func badge(_ id: String, size: CGFloat = 34) -> Icon3D {
        Icon3D(symbol: of(id), colors: colors(id), size: size)
    }
}
