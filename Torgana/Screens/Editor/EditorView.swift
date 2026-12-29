import SwiftUI
import PhotosUI

// Подать или изменить объявление. 21.12 (владелец: «очень удобно и понятно»): пять коротких шагов — «Что продаёте?»
// (поиск раздела словами и плитки с полкой подразделов), фото, характеристики, цена и описание, проверка со списком
// «что готово» и превью. Сверху «Шаг N из 5 · …», на кнопке — что дальше. Публикуется после проверки модератором.
// Данные и действия — EditorModel, шаги — EditorCategoryStep, EditorPhotosStep, EditorSpecsStep, EditorPriceStep, EditorReviewStep.
struct EditorView: View {
    let editId: Int?

    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var nav: Nav
    @Environment(\.dismiss) private var dismiss
    @StateObject private var m: EditorModel
    @ObservedObject private var net = Connectivity.shared
    @State private var picked: [PhotosPickerItem] = []
    @State private var gridW: CGFloat = 0
    @State private var cityPicker = false
    /// Длинный список (марка) или модель из списка марки — выбор с поиском.
    @State private var listField: FieldDef?
    /// «Продолжить черновик?» — нажали «+», а начатое не закончено.
    @State private var drafts: [DraftItem] = []
    @State private var askDraft = false
    private struct Opened: Equatable { let on: Bool; let draft: Int? }

    init(editId: Int? = nil) {
        self.editId = editId
        _m = StateObject(wrappedValue: EditorModel(editId: editId))
    }

    var body: some View {
        Group {
            if let id = m.done {
                success(id)
            } else if editId != nil && !m.loaded {
                editLoading
            } else {
                wizard
            }
        }
        .sitePage()
        .task {
            await m.prefill()
            if editId == nil && nav.tab == .post { await enter() }
        }
        // Открыли «+» (или «Продолжить» у черновика) — и ушли с подачи, не закончив.
        .onChange(of: Opened(on: nav.tab == .post, draft: nav.draftId)) { was, now in
            guard editId == nil, m.loaded else { return }
            if now.on && (!was.on || now.draft != nil) { Task { await enter() } }
            else if was.on && !now.on, m.leave(still: { nav.tab != .post }) { app.show("Сохранено в Черновиках") }
        }
        .onAppear { syncDock() }
        .onChange(of: m.done) { _, _ in syncDock() }
        .onChange(of: app.me?.id) { _, _ in syncDock() }
        .onChange(of: app.meKnown) { _, _ in syncDock() }
        // Заполненное — сразу в черновик (новое объявление): выгрузка приложения ничего не теряет.
        .onChange(of: m.draft) { _, d in if editId == nil && m.loaded && m.done == nil { EditorDrafts.save(d, server: m.serverDraft) } }
        // Сеть вернулась — догрузить фото и отправить, если отправку оборвало.
        .onChange(of: net.restored) { _, _ in m.networkBack() }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { await m.add(items) }
        }
        #if DEBUG
        .onAppear { m.demoStep() }
        .onChange(of: app.config?.categories.count ?? 0) { _, _ in m.demoStep() }
        #endif
        .sheet(item: $listField) { f in
            OptionPicker(title: f.label, options: m.listOptions(f) ?? [], value: m.attrBinding(f))
        }
        .sheet(isPresented: $askDraft) {
            DraftPicker(items: drafts) { id in askDraft = false; Task { await m.open(draft: id) } } all: { askDraft = false; nav.open(path: "/profile?status=drafts") } fresh: { askDraft = false }
        }
        .sheet(isPresented: $cityPicker) { OptionPicker(title: "Город", options: app.cities, value: $m.city) }
    }

    private func enter() async {
        #if DEBUG
        if UserDefaults.standard.integer(forKey: "step") > 0 || UserDefaults.standard.string(forKey: "sheet") != nil { return }   // снимки шагов
        #endif
        if let id = nav.draftId { nav.draftId = nil; await m.open(draft: id); return }
        drafts = await m.enter()
        if !drafts.isEmpty && nav.tab == .post { askDraft = true }
    }

    /// Изменение: пока объявление не пришло — загрузка; не пришло — понятная ошибка, а не пустая форма.
    private var editLoading: some View {
        VStack(alignment: .leading, spacing: 0) {
            PageHeader(title: m.stepTitle) { dismiss() }
            if let loadError = m.loadError {
                LoadFailed(title: "Не открылось", error: loadError, retry: m.prefill).padding(.top, 8)
            } else { LoadingView() }
            Spacer()
        }
        .padding(.horizontal, 20)
    }

    /// Пока заполняют форму, вместо нижнего меню — панель «Далее» / «Опубликовать». Кто вошёл, ещё не знаем — тоже она:
    /// иначе при медленной связи меню закрывало «Далее».
    private func syncDock() { if editId == nil { nav.editorDock = (app.me != nil || !app.meKnown) && m.done == nil } }

    // MARK: шаги (решение 26.11): стрелка и заголовок шага, тонкие полоски, без пояснений; шаг 3 — превью страницы объявления.
    private var wizard: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    PageHeader(title: m.stepTitle) {
                        // правка открывается на «Проверке» — с неё стрелка закрывает, а не листает шаги назад
                        if editId != nil && m.step == EditorModel.stepCount - 1 { dismiss() }
                        else if m.step > 0 { m.go(m.step - 1) } else if editId != nil { dismiss() } else { nav.leavePost() }
                    }
                    .id("top")
                    stepsBar.padding(.top, 12)
                    if let stepError = m.stepError {
                        Label(stepError, systemImage: "exclamationmark.circle").font(.on(14, .semibold)).foregroundStyle(T.danger)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(T.dangerSoft))
                            .padding(.top, 14)
                    }
                    Group {
                        switch m.step {
                        case 0: EditorCategoryStep(m: m)
                        case 1: EditorPhotosStep(m: m, picked: $picked, gridW: $gridW)
                        case 2: EditorSpecsStep(m: m, listField: $listField)
                        case 3: EditorPriceStep(m: m, cityPicker: $cityPicker)
                        default: EditorReviewStep(m: m)
                        }
                    }
                    .padding(.top, 20)
                }
                .padding(.horizontal, 20)
                Color.clear.frame(height: 24)
            }
            .scrollDismissesKeyboard(.interactively)
            // Панель «Далее» — частью безопасной зоны: прокрутка знает о ней и не прячет под ней поле, в котором печатают
            // (над клавиатурой панель поднимается вместе с ней).
            .safeAreaInset(edge: .bottom, spacing: 0) { dock }
            .onChange(of: m.agree.nudge) { _, _ in withAnimation { proxy.scrollTo("agree", anchor: .center) } }   // не отметили согласие — показываем строку
            .onChange(of: m.step) { _, _ in
                let to = m.jump ?? "top"
                m.jump = nil
                Task { @MainActor in try? await Task.sleep(for: .milliseconds(60)); withAnimation { proxy.scrollTo(to, anchor: .top) } }
            }
        }
    }

    /// Полоски шагов (нажатие — к шагу) и подпись «Шаг 2 из 5 · Фото»; справа — сколько осталось или что черновик сохранён.
    private var stepsBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                ForEach(0..<EditorModel.stepCount, id: \.self) { i in
                    Capsule().fill(i <= m.step ? AnyShapeStyle(T.accentFill) : AnyShapeStyle(T.sunken)).frame(height: 5)
                        .padding(.vertical, 6).contentShape(Rectangle())
                        .onTapGesture { m.go(i) }
                }
            }
            HStack {
                Text("Шаг \(m.step + 1) из \(EditorModel.stepCount) · \(EditorModel.stepNames[m.step])").font(.on(12.5, .bold)).foregroundStyle(T.accent)
                Spacer(minLength: 8)
                Group {
                    if m.step == 2, !m.requiredLeft.isEmpty {
                        Text("Осталось \(m.requiredLeft.count) \(Fmt.plural(m.requiredLeft.count, "поле", "поля", "полей"))")
                    } else if editId == nil, !m.draft.isEmpty {
                        Label("Черновик сохранён", systemImage: "checkmark").labelStyle(TightLabel())
                    }
                }
                .font(.on(12, .semibold)).foregroundStyle(T.faint)
            }
        }
    }

    // Нижняя панель: «Далее» (тёмная) / «Опубликовать» (синяя). Назад — стрелкой в шапке.
    private var dock: some View {
        Group {
            if m.step < EditorModel.stepCount - 1 {
                Button { m.go(m.step + 1) } label: {
                    HStack(spacing: 6) {
                        Text("Далее")
                        Text("· \(EditorModel.stepNames[m.step + 1])").opacity(0.65).font(.on(15, .medium))
                    }
                }
                .buttonStyle(TButton(kind: .dark, height: 50))
            } else {
                SendButton(title: editId == nil ? "Опубликовать" : "Сохранить", phase: m.sentOk ? .ok : m.busy ? .busy : .idle, height: 50) { Task { await m.submit() } }
                .disabled(m.uploading)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(T.card.opacity(0.96)).shadow(color: Color(hex: 0x101010).opacity(0.14), radius: 18, y: 12))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(T.line, lineWidth: 1))
        .padding(.horizontal, 12).padding(.bottom, 4)
    }

    private func success(_ id: Int) -> some View {
        var buttons: [(title: String, action: () -> Void)] = [("Мои объявления", { reset(); nav.open(path: "/profile?status=pending") })]   // отправленное — «На проверке»
        if editId == nil, m.category == "services", app.me?.business == nil {   // услуга, а статуса нет — предложить его
            buttons.append(("Указать статус: самозанятый, ИП", { reset(); nav.push(.settings(.status)) }))
        } else if editId == nil { buttons.append(("Подать ещё", { reset() })) }
        return FigureDoneView(fig: .card, photo: cover, title: editId == nil ? "Отправили на проверку" : "Изменения отправлены",
                              sub: "Модератор проверит объявление и опубликует его. Мы пришлём уведомление.", buttons: buttons)
    }

    /// Первое фото — на плитке, которая перевернётся в зелёную.
    private var cover: Image? { m.photos.first?.image.map { Image(uiImage: $0) } }

    private func reset() {
        m.reset()
        if editId != nil { dismiss() }
    }
}
