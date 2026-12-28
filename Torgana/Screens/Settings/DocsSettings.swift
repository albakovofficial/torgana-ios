import SwiftUI

// Настройки → «Документы»: лицензии на услуги (сайт 1.144.0, settings-docs.js).
struct DocsSettings: View {
    @EnvironmentObject private var app: AppState
    @State private var d: MyServiceDocs?
    @State private var error: String?
    @State private var editing: DocRule?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let d {
                if d.docs.isEmpty {
                    Text("Документов пока нет. Они нужны только там, где закон требует лицензию или запись в реестре: медицина, перевозка пассажиров, охрана, экскурсии и другое.")
                        .font(.on(15)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true).panel(radius: 22, padding: 16)
                }
                ForEach(d.docs, id: \.kind) { x in if let r = d.rules.first(where: { $0.id == x.kind }) { row(x, r) } }
                Menu {
                    ForEach(d.rules.filter { r in !d.docs.contains { $0.kind == r.id } }) { r in Button(r.title) { editing = r } }
                } label: { Label("Добавить документ", systemImage: "plus").font(.on(16, .bold)).foregroundStyle(T.onInk).frame(maxWidth: .infinity).frame(height: 52).background(Capsule().fill(T.ink)) }
            } else if let error { LoadFailed(error: error) { await load() } } else { LoadingView() }
        }
        .task { await load() }
        .sheet(item: $editing) { r in DocEditSheet(rule: r, doc: d?.docs.first { $0.kind == r.id }) { await load() } }
    }

    private func row(_ x: ServiceDoc, _ r: DocRule) -> some View {
        let tone = x.status == "verified" ? T.good : x.status == "pending" ? T.warn : T.danger
        return Button { editing = r } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.title).font(.on(16, .semibold)).foregroundStyle(T.text)
                    Text("№ \(x.number ?? "") · \(x.holder ?? "")").font(.on(14)).foregroundStyle(T.muted)
                    if let n = x.note, !n.isEmpty { Text(n).font(.on(14)).foregroundStyle(T.danger) }
                    Text(x.label).font(.on(13, .bold)).foregroundStyle(tone)
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(T.muted)
            }
            .panel(radius: 22, padding: 16)
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        do { d = try await API.shared.get("/api/me/service-docs"); error = nil }
        catch { if !error.isCancellation { self.error = error.userMessage("Не получилось загрузить") } }
    }
}

private struct DocEditSheet: View {
    let rule: DocRule
    let doc: ServiceDoc?
    var after: () async -> Void
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var form = DocForm()
    @State private var busy = false
    @State private var sure = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(rule.title).font(.on(22, .heavy)).foregroundStyle(T.text)
                Text("\(rule.doc). Модератор сверит номер с реестром.").font(.on(15)).foregroundStyle(T.muted).fixedSize(horizontal: false, vertical: true)
                DocFields(form: $form, rule: rule)
                Button { Task { await save() } } label: { if busy { ProgressView().tint(.white) } else { Text("Сохранить") } }.buttonStyle(TButton(kind: .dark)).disabled(busy)
                if doc != nil { Button("Удалить документ") { sure = true }.buttonStyle(TButton(kind: .danger)) }
            }
            .padding(20).padding(.top, 6)
        }
        .background(T.bg.ignoresSafeArea())
        .presentationDetents([.large]).presentationDragIndicator(.visible).presentationCornerRadius(28)
        .onAppear { form.fill(doc) }
        .confirmationDialog("Удалить документ? Номер и файлы сотрутся, плашка «Проверен» пропадёт.", isPresented: $sure, titleVisibility: .visible) {
            Button("Удалить", role: .destructive) { Task { await remove() } }
        }
    }

    private func save() async {
        if let e = form.fieldsProblem(rule) { app.show(e, bad: true); return }
        busy = true; defer { busy = false }
        do { try await DocAPI.save(rule.id, form); Haptic.success(); app.show("Отправлено на проверку"); dismiss(); await after() } catch { app.fail(error) }
    }
    private func remove() async {
        do {
            let _: JSONValue = try await API.shared.send("DELETE", "/api/me/service-docs/\(rule.id)", body: Optional<[String: String]>.none)
            app.show("Документ удалён"); dismiss(); await after()
        } catch { app.fail(error) }
    }
}
