import SwiftUI

// Подача: услуге по закону нужна лицензия — просим номер прямо на шаге «Цена и описание» (сайт 1.144.0, editor-docs.js).
// Какие слова требуют документа, решает сервер.
extension EditorModel {
    var docKey: String { category == "services" ? "\(category)|\(autoName)|\(text)|\(attrs.sorted { $0.key < $1.key })" : "" }

    func loadDoc() async {
        guard category == "services" else { doc = DocForm(); return }
        let body: [String: JSONValue] = ["id": .number(Double(editId ?? 0)), "category": .string(category), "title": .string(autoName), "description": .string(text), "attrs": .object(attrsJSON)]
        guard let r = try? await API.shared.post("/api/me/service-docs/check", body, as: DocCheckResult.self), !Task.isCancelled else { return }   // не ответил — проверит при отправке
        doc.take(r.need)
    }
    /// Перед объявлением: без документа сервер его не примет.
    func saveDoc() async throws {
        if let n = doc.need, n.doc.open { try await DocAPI.save(n.rule.id, doc) }
    }
}

struct EditorDocCard: View {
    @ObservedObject var m: EditorModel
    @State private var noDoc = false

    var body: some View {
        Group {
            if let n = m.doc.need {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "checkmark.shield").font(.system(size: 21, weight: .semibold)).foregroundStyle(n.doc.open ? T.warn : T.good)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(title(n)).font(.on(17, .bold)).foregroundStyle(T.text)
                            Text(why(n)).font(.on(15)).foregroundStyle(T.text2)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    if n.doc.open {
                        if let note = n.doc.note, !note.isEmpty { Text("Прошлый не подошёл: \(note)").font(.on(14.5, .semibold)).foregroundStyle(T.danger).fixedSize(horizontal: false, vertical: true) }
                        DocFields(form: $m.doc, kind: n.rule.id)
                        Button { withAnimation { noDoc.toggle() } } label: { Text("У меня нет такого документа").font(.on(15, .semibold)).foregroundStyle(T.accent).frame(minHeight: 32) }.buttonStyle(.plain)
                        if noDoc, let w = n.rule.without {
                            Text(w + ((n.words ?? []).isEmpty ? "" : " Уберите из текста: \((n.words ?? []).map { "«\($0)»" }.joined(separator: ", "))."))
                                .font(.on(15)).foregroundStyle(T.text).fixedSize(horizontal: false, vertical: true)
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))
                        }
                    }
                }
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(n.doc.open ? T.warnSoft : T.goodSoft))
                .id("doc")
            }
        }
        .task(id: m.docKey) {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { await m.loadDoc() }
        }
    }

    private func title(_ n: DocNeed) -> String {
        n.doc.open ? "Нужен документ: \(n.rule.low)" : n.doc.status == "verified" ? "Документ проверен" : "Документ отправлен на проверку"
    }
    private func why(_ n: DocNeed) -> String {
        if !n.doc.open { return "\(n.rule.doc), № \(n.doc.number ?? ""). Указывать снова не нужно." }
        let w = n.words ?? []
        return (w.isEmpty ? "" : "В тексте есть \(w.map { "«\($0)»" }.joined(separator: ", ")). ") + (n.by == "moderator" ? "Документ запросил модератор." : "Такие услуги оказывают по документу: \(n.rule.law ?? "").")
    }
}

/// Номер, на кого выдан и файлы — в подаче и в настройках.
struct DocFields: View {
    @Binding var form: DocForm
    let kind: String
    @EnvironmentObject private var app: AppState
    @State private var importing = false
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field("Номер документа", "Как в реестре", $form.number)
            field("На кого выдан", "ИП или название организации", $form.holder)
            ForEach(form.files) { f in
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.fill").foregroundStyle(T.accent)
                    Text(f.name ?? "Файл").font(.on(15, .semibold)).foregroundStyle(T.text).lineLimit(1)
                    Spacer(minLength: 6)
                    Button("Удалить") { Task { do { form.files = try await DocAPI.remove(f.id) } catch { app.fail(error) } } }.font(.on(14, .semibold)).foregroundStyle(T.danger).buttonStyle(.plain)
                }
                .padding(.horizontal, 14).frame(height: 48).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))
            }
            if form.files.count < 3 {
                Button { importing = true } label: { if busy { ProgressView() } else { Label("Приложить файл", systemImage: "plus") } }
                    .buttonStyle(TButton(kind: .soft, height: 46)).disabled(busy)
            }
            Text("Файл — по желанию, его видит только модератор. После проверки номер и на кого выдан документ увидят покупатели. Паспорт присылать не нужно.")
                .font(.on(13.5)).foregroundStyle(T.text2).fixedSize(horizontal: false, vertical: true)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: DocAPI.types) { r in
            guard case .success(let url) = r else { return }
            Task { busy = true; defer { busy = false }; do { form.files = try await DocAPI.upload(kind, url); Haptic.success() } catch { app.fail(error, "Не получилось загрузить файл") } }
        }
    }

    private func field(_ t: String, _ hint: String, _ v: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t).font(.on(14, .semibold)).foregroundStyle(T.text2)
            TextField(hint, text: v).autocorrectionDisabled().font(.on(16))
                .padding(.horizontal, 16).frame(height: 50).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(T.card))
        }
    }
}
