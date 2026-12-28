import SwiftUI

// «Хочу так же» в переписке: работа мастера в сообщении и полоса над полем ввода, пока оно не отправлено.
struct WorkChip: View {
    let work: ChatWork
    let mine: Bool
    @EnvironmentObject private var nav: Nav

    var body: some View {
        Button { if work.gone != true { nav.push(.work(work.id)) } } label: {
            HStack(spacing: 10) {
                Group {
                    if let u = API.shared.media(work.photo) { RemoteImage(url: u) } else { Image(systemName: "photo").font(.system(size: 17)).opacity(0.8) }
                }
                .frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(work.gone == true ? "Работу убрали" : "Хочу так же").font(.on(12.5)).opacity(0.85)
                    Text(work.title).font(.on(14.5, .bold)).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(mine ? Color.white : T.text)
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(mine ? Color.white.opacity(0.18) : T.surface))
        }
        .buttonStyle(.plain)
    }
}

struct WorkDraftBar: View {
    let title: String
    let drop: () -> Void
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "photo.on.rectangle").foregroundStyle(T.accent)
            VStack(alignment: .leading, spacing: 1) {
                Text("Хочу так же").font(.on(12, .semibold)).foregroundStyle(T.accent)
                Text(title).font(.on(13)).foregroundStyle(T.text2).lineLimit(1)
            }
            Spacer()
            Button(action: drop) { Image(systemName: "xmark").foregroundStyle(T.muted) }.buttonStyle(.plain).accessibilityLabel("Не прикладывать работу")
        }
        .padding(.horizontal, 16).padding(.top, 10)
    }
}
