import SwiftUI

// Настройки → «Статус продавца» (сайт 1.146.0, seller-status.js): частное лицо, самозанятый, ИП, компания.
// Выбор → данные → проверка: самозанятого подтверждает налоговая, имя и реестры сверяет модератор.
struct StatusSettings: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @State private var picked: String?
    @State private var filling = false
    @State private var name = ""
    @State private var inn = ""
    @State private var ogrn = ""
    @State private var file: URL?
    @State private var importing = false
    @State private var phase = SendButton.Phase.idle
    @State private var sure: Sure?

    private enum Sure: String, Identifiable { case withdraw, drop, change; var id: String { rawValue } }
    private static let kinds: [(id: String, title: String, sub: String)] = [
        ("priv", "Частное лицо", "Продаю свои вещи"), ("self", "Самозанятый", "Без ИП, плачу налог в\u{00A0}приложении «Мой\u{00A0}налог»"),
        ("ip", "ИП", "В том числе на налоге для самозанятых"), ("org", "ООО или другая компания", "Продаю от имени компании")]

    private var b: BizCheck? { app.me?.business }
    private var current: String { b?.kind ?? "priv" }
    private var kind: String { picked ?? current }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let b, b.status == "pending" { sent(b) } else if filling { form } else { pick }
            if b?.registered == true {   // галочка бренда — у ИП и компаний
                SettingsGroup {
                    SettingsRow(icon: "checkmark.seal.fill", color: Tint.sky, title: "Галочка бренда", sub: "для владельцев товарного знака",
                                status: app.me?.badges?.tm != nil ? RowStatus(text: "Готово", tone: .ok) : nil, last: true) { nav.push(.business(.brand)) }
                }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: DocAPI.types) { r in if case .success(let u) = r { file = u } }
        .confirmationDialog(sure == .change ? "Сменить статус?" : sure == .drop ? "Убрать статус?" : "Отозвать заявку?", isPresented: Binding(get: { sure != nil }, set: { if !$0 { sure = nil } }), titleVisibility: .visible, presenting: sure) { s in
            switch s {
            case .change: Button("Сменить") { fill() }
            case .drop: Button("Убрать", role: .destructive) { Task { await drop() } }
            case .withdraw: Button("Отозвать", role: .destructive) { Task { await drop() } }
            }
        } message: { s in
            Text(s == .change ? "Плашка «\(b?.title ?? "")» пропадёт, пока мы проверяем новый статус." : s == .drop ? "Покупатели увидят «Частное лицо». Если есть галочка бренда, она тоже пропадёт." : "Данные сотрём. Отправить заявку можно будет заново.")
        }
        #if DEBUG   // снимки CI: «#sheet-self» — заявка самозанятого
        .task { if UserDefaults.standard.string(forKey: "sheet") == "self" { picked = "self"; fill() } }
        #endif
    }

    // MARK: выбор

    private var pick: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let b, b.status == "rejected" { rejected(b) }
            if let b, b.status == "verified", let s = app.me?.status {
                Text("Так видят покупатели").font(.on(14)).foregroundStyle(T.muted).padding(.horizontal, 4).padding(.bottom, -6)
                SellerPlates(status: s, docs: nil)
            }
            VStack(spacing: 8) { ForEach(Self.kinds, id: \.id) { k in option(k) } }
            Text(kind == "priv" ? "Частному лицу подтверждать ничего не нужно." : "Плашка бесплатная. Статус проверяем один раз, дальше он стоит во всех объявлениях.")
                .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
            if kind != current {
                Button(kind == "priv" ? "Сохранить" : "Дальше") { if kind == "priv" { sure = .drop } else if b?.status == "verified" { sure = .change } else { fill() } }.buttonStyle(TButton(kind: .dark))
            } else if b?.status == "rejected" {
                Button("Исправить данные") { fill() }.buttonStyle(TButton(kind: .dark))
            }
        }
    }
    private func option(_ k: (id: String, title: String, sub: String)) -> some View {
        let on = kind == k.id
        return Button { Haptic.select(); picked = k.id } label: {
            HStack(spacing: 13) {
                DocMedal(size: 52, seal: Seal(rawValue: k.id) ?? .priv)
                VStack(alignment: .leading, spacing: 2) { Text(k.title).font(.on(17, .bold)).foregroundStyle(T.text); Text(k.sub).font(.on(14)).foregroundStyle(T.muted) }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(on ? Color.white : .clear)
                    .frame(width: 24, height: 24).background(Circle().fill(on ? Seal.ip.dot : .clear)).overlay(Circle().strokeBorder(on ? Color.clear : T.line, lineWidth: 2))
            }
            .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(T.raised))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(on ? Seal.ip.dot : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func rejected(_ b: BizCheck) -> some View {
        Label("Статус не подтверждён. \(b.note ?? "")", systemImage: "exclamationmark.circle.fill").font(.on(14.5, .semibold)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true)
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(T.dangerSoft))
    }

    // MARK: данные

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) { DocMedal(size: 44, seal: Seal(rawValue: kind) ?? .org); Text(kind == "self" ? "Самозанятый" : kind == "ip" ? "ИП" : "Компания").font(.on(20, .heavy)).foregroundStyle(T.text) }
            if let b, b.status == "rejected", b.kind == kind { rejected(b) }
            if kind == "self" {
                LabeledField(label: "Фамилия, имя и отчество") { TextField("Как в справке", text: $name).textContentType(.name).modifier(InputBox()) }
                LabeledField(label: "ИНН") { TextField("12 цифр", text: $inn).keyboardType(.numberPad).modifier(InputBox()) }
                LabeledField(label: "Справка о постановке на учёт") {
                    VStack(alignment: .leading, spacing: 10) {
                        if let f = file?.lastPathComponent ?? (b?.kind == "self" ? b?.files?.first?.name : nil) { Label(f, systemImage: "doc.text").font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(1).truncationMode(.middle) }
                        Button { importing = true } label: { Label(file == nil ? "Приложить файл" : "Заменить файл", systemImage: "plus") }.buttonStyle(TButton(kind: .soft))
                        Text("Её можно скачать в приложении «Мой налог». Подойдёт PDF или снимок экрана.").font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                    }
                }
            } else {
                LabeledField(label: "Название") { TextField(kind == "ip" ? "ИП Иванов Иван Иванович" : "ООО «Ромашка»", text: $name).autocorrectionDisabled().modifier(InputBox()) }
                LabeledField(label: "ИНН") { TextField(kind == "ip" ? "12 цифр" : "10 цифр", text: $inn).keyboardType(.numberPad).modifier(InputBox()) }
                LabeledField(label: kind == "ip" ? "ОГРНИП" : "ОГРН") { TextField(kind == "ip" ? "15 цифр" : "13 цифр", text: $ogrn).keyboardType(.numberPad).modifier(InputBox()) }
            }
            Text(kind == "self" ? "ФИО, ИНН и справку видит только модератор. Покупатели видят имя из профиля." : "Название и номер из реестра увидят покупатели. ИНН видит только модератор.")
                .font(.on(14)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
            SendButton(title: kind == "self" ? "Проверить статус" : "Отправить на проверку", phase: phase, kind: .dark) { Task { await send() } }
            Button("Назад") { withAnimation { filling = false } }.buttonStyle(TButton(kind: .soft))
        }
    }

    // MARK: на проверке

    private func sent(_ b: BizCheck) -> some View {
        let npd = b.npd?.state ?? "", me = b.selfEmployed
        let first: (Bool, String, String) = me
            ? (npd == "yes", "Статус самозанятого", npd == "yes" ? "Ответ налоговой получен" : npd == "down" ? "Налоговая пока не ответила, спросим ещё раз" : "Спрашиваем налоговую")
            : (true, "Данные отправлены", "\(b.name ?? ""), \(Fmt.day(b.at))")
        return VStack(spacing: 14) {
            VStack(spacing: 4) {
                DocMedal(size: 72, animated: true, seal: Seal(rawValue: b.kind ?? "") ?? .org).padding(.bottom, 8)
                Text(npd == "yes" ? "Налоговая подтвердила статус" : "Заявка на проверке").font(.on(21, .heavy)).foregroundStyle(T.text)
                Text(me ? "Осталось сверить имя со справкой." : "Модератор сверит данные с реестром.").font(.on(15)).foregroundStyle(T.text2)
            }
            .multilineTextAlignment(.center).padding(.vertical, 24).padding(.horizontal, 16).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Seal.ip.bg))
            VStack(alignment: .leading, spacing: 16) {
                step(first)
                step((false, "Проверка модератора", "Обычно в тот же день"))
                step((false, "Плашка «\(b.title ?? "Статус")»", "Появится в профиле и объявлениях"))
            }
            .panel(radius: 22, padding: 18)
            Button("Отозвать заявку") { sure = .withdraw }.buttonStyle(TButton(kind: .soft))
        }
    }
    private func step(_ s: (Bool, String, String)) -> some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: s.0 ? "checkmark" : "clock").font(.system(size: 11, weight: .heavy)).foregroundStyle(s.0 ? .white : T.muted).frame(width: 26, height: 26).background(Circle().fill(s.0 ? AnyShapeStyle(Seal.ip.dot) : AnyShapeStyle(T.sunken)))
            VStack(alignment: .leading, spacing: 1) { Text(s.1).font(.on(16, .semibold)).foregroundStyle(T.text); Text(s.2).font(.on(14)).foregroundStyle(T.muted) }.fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: действия

    private func fill() {
        if let b, b.kind == kind { name = b.selfEmployed ? b.fullName ?? "" : b.name ?? ""; inn = b.inn ?? ""; ogrn = b.ogrn ?? "" } else { name = ""; inn = ""; ogrn = "" }
        file = nil
        withAnimation { filling = true }
    }
    private func send() async {
        do {
            var got: BizCheck?
            try await SendButton.run($phase) { got = try await StatusAPI.send(kind: kind, name: name, inn: inn, ogrn: ogrn, file: file) }
            phase = .idle
            if got?.status != "rejected" { filling = false; picked = nil }
        } catch { app.fail(error, "Не получилось отправить") }
    }
    private func drop() async {
        do { try await StatusAPI.drop(); picked = nil; filling = false; app.show("Готово") } catch { app.fail(error) }
    }
}
