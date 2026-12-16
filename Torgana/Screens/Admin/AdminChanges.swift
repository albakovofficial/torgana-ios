import SwiftUI

// «Что изменил продавец» (16.12, вариант C): первая вкладка «Изменения» в проверке объявления.
// Сводку «было → стало» собирает сервер (lib/edit-diff.js, как на сайте): по пунктам, для названия и описания —
// разметка по словам (убрано — зачёркнуто красным, добавлено — зелёным), фото — какие были и какие добавлены.

/// d.edit в GET /api/admin/listings/:id — все правки с последнего решения модератора одной сводкой.
struct AdminEdit: Decodable, Hashable {
    let at: Double?
    let times: Int?
    let count: Int
    let rows: [Row]
    let photos: Photos?

    struct Row: Decodable, Hashable {
        let key: String
        let label: String
        let old: String
        let new: String
        /// [["=", "без изменений"], ["-", "убрано"], ["+", "добавлено"]] — только у названия и описания.
        let diff: [[String]]?
    }
    struct Photos: Decodable, Hashable {
        let was: [String]
        let now: [String]
        let added: [String]
        let removed: Int?
        let count: [Int]?   // правки до 1.104.0: только сколько было и стало
    }
}

struct AdminChangesPanel: View {
    let edit: AdminEdit
    let seller: AdminListingPage.Seller

    private static let wasBg = Color(red: 0.984, green: 0.953, blue: 0.949), nowBg = Color(red: 0.902, green: 0.965, blue: 0.933)
    private static let wasInk = Color(red: 0.706, green: 0.137, blue: 0.094), nowInk = Color(red: 0.059, green: 0.420, blue: 0.263)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Avatar(name: seller.name, url: seller.avatar, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    (Text(seller.name).font(.on(14.5, .bold)) + Text((edit.times ?? 1) > 1 ? " изменил(а) объявление \(edit.times ?? 1) раза" : " изменил(а) объявление").font(.on(14.5)))
                        .foregroundStyle(T.text)
                    if let at = edit.at {
                        Text(Fmt.dayTime(at) + ((edit.times ?? 1) > 1 ? " · вместе, с последнего решения" : "")).font(.on(12.5)).foregroundStyle(T.muted)
                    }
                }
            }
            ForEach(edit.rows, id: \.key) { row($0) }
            if let p = edit.photos { photos(p) }
        }
        .panel(radius: 22, padding: 16)
    }

    private func row(_ r: AdminEdit.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(r.label).font(.on(13.5, .bold)).foregroundStyle(T.text)
            HStack(alignment: .center, spacing: 6) {
                cell("Было", r.diff.map { marked($0, side: "-") } ?? Text(r.old), bg: Self.wasBg, ink: Self.wasInk)
                Image(systemName: "arrow.right").font(.system(size: 12, weight: .bold)).foregroundStyle(T.muted)
                cell("Стало", r.diff.map { marked($0, side: "+") } ?? Text(r.new).bold(), bg: Self.nowBg, ink: Self.nowInk)
            }
        }
    }

    private func cell(_ cap: String, _ text: Text, bg: Color, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(cap.uppercased()).font(.on(11, .bold)).kerning(0.4).foregroundStyle(ink)
            text.font(.on(14.5)).foregroundStyle(Color(red: 0.086, green: 0.102, blue: 0.169)).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(bg))
    }

    /// Было — без добавленного, убранное зачёркнуто красным; стало — без убранного, добавленное зелёным (как на сайте).
    private func marked(_ parts: [[String]], side: String) -> Text {
        var out = AttributedString()
        for p in parts where p.count == 2 && (p[0] == "=" || p[0] == side) {
            var piece = AttributedString(p[1])
            if p[0] == "-" {
                piece.foregroundColor = Self.wasInk; piece.strikethroughStyle = .single; piece.backgroundColor = Color(red: 0.992, green: 0.925, blue: 0.918)
            } else if p[0] == "+" {
                piece.foregroundColor = Self.nowInk; piece.font = .on(14.5, .semibold); piece.backgroundColor = Color(red: 0.867, green: 0.957, blue: 0.910)
            }
            out += piece
        }
        return Text(out)
    }

    @ViewBuilder private func photos(_ p: AdminEdit.Photos) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let c = p.count, c.count == 2 {
                Text("Фото · было \(c[0]), стало \(c[1])").font(.on(13.5, .bold)).foregroundStyle(T.text)
            } else {
                let kept = p.now.filter { !p.added.contains($0) }
                Text("Фото · было \(p.was.count), стало \(p.now.count)" + ((p.removed ?? 0) > 0 ? " · убрано \(p.removed ?? 0)" : ""))
                    .font(.on(13.5, .bold)).foregroundStyle(T.text)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(kept, id: \.self) { thumb($0, size: 56) }
                        if !p.added.isEmpty && !kept.isEmpty { Text("+").font(.on(15, .bold)).foregroundStyle(T.muted) }
                        ForEach(p.added, id: \.self) { u in
                            thumb(u, size: 64)
                                .padding(2)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(T.accentFill))
                                .overlay(alignment: .topLeading) {
                                    Text("Новое").font(.on(10.5, .heavy)).foregroundStyle(.white).padding(.horizontal, 6).frame(height: 18)
                                        .background(Capsule().fill(T.accentFill)).padding(6)
                                }
                        }
                    }
                }
            }
        }
    }

    private func thumb(_ u: String, size: CGFloat) -> some View {
        Color.clear.frame(width: size, height: size)
            .overlay(RemoteImage(url: API.shared.media(u)))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
