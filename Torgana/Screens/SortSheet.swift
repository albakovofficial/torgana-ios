import SwiftUI

// 1.2 (сайт 1.80.0, холст «Торгана — сортировка и продвижение»): сортировка выдачи — шторка снизу, четыре варианта
// с пояснением. «Рекомендуемые» — порядок сервера (lib/rank.js), продвижение на отмеченных местах; остальные — без него.
enum SortOption: String, CaseIterable, Identifiable {
    case rec = "", new, cheap, expensive
    var id: String { rawValue }
    var title: String {
        switch self {
        case .rec: return "Рекомендуемые"
        case .new: return "Сначала новые"
        case .cheap: return "Дешевле"
        case .expensive: return "Дороже"
        }
    }
    var sub: String {
        switch self {
        case .rec: return "Свежие и подходящие объявления надёжных продавцов. Продвигаемые — на отмеченных местах"
        case .new: return "По времени публикации, без продвижения"
        case .cheap: return "Сначала низкая цена, без продвижения"
        case .expensive: return "Сначала высокая цена, без продвижения"
        }
    }
    static func of(_ raw: String) -> SortOption { SortOption(rawValue: raw == "rec" ? "" : raw) ?? .rec }
}

struct SortSheet: View {
    @Binding var sort: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Сортировка").font(.on(20, .bold)).foregroundStyle(T.text).padding(.horizontal, 4).padding(.bottom, 6)
            ForEach(SortOption.allCases) { o in
                let on = SortOption.of(sort) == o
                Button {
                    Haptic.tap()
                    sort = o.rawValue
                    dismiss()
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(o.title).font(.on(16, .semibold)).foregroundStyle(T.text)
                            Text(o.sub).font(.on(13)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 8)
                        ZStack {
                            Circle().strokeBorder(on ? Color.clear : T.line, lineWidth: 2)
                            if on { Circle().fill(T.accentFill); Circle().fill(.white).frame(width: 8, height: 8) }
                        }
                        .frame(width: 24, height: 24)
                    }
                    .padding(.vertical, 13).padding(.horizontal, 4)
                    .contentShape(Rectangle())
                    .overlay(alignment: .bottom) { T.line.opacity(0.7).frame(height: 1) }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 16).padding(.top, 20)
        .presentationDetents([.height(430)])
        .presentationDragIndicator(.visible)
        .presentationBackground(T.card)
    }
}
