import SwiftUI

/// Definições → Claude Code: o que aprovaste e recusaste no painel.
struct ApprovalLogCard: View {
    @ObservedObject var log = ApprovalLog.shared
    @StateObject private var expanded = Box<Set<UUID>>([])
    @StateObject private var confirming = Box(false)

    var body: some View {
        if !log.records.isEmpty || log.saveFailed {
            SettingsCard(title: "Decisões no painel",
                         footer: "Guardadas só neste Mac, até 30 dias, sem cifra. Pedidos que pareçam ter uma chave ficam sem o texto.") {
                if log.saveFailed {
                    Text("Não consegui gravar o registo no disco.")
                        .font(DS.meta).foregroundStyle(Color.waitingText).padding(DS.md)
                    RowDivider()
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(log.records) { r in
                            if r.id != log.records.first?.id { RowDivider() }
                            row(r)
                        }
                    }
                }
                // Com uma linha aberta há sempre espaço para ler o comando.
                .frame(height: min(max(CGFloat(log.records.count) * 48, expanded.value.isEmpty ? 48 : 180), 260))
                RowDivider()
                HStack(spacing: DS.md) {
                    Spacer()
                    if confirming.value {
                        Text("Apagar o registo todo?").font(DS.meta).foregroundStyle(Color.text2)
                        textLink("Apagar", color: .attentionText) { log.clear(); confirming.value = false }
                        textLink("Não") { confirming.value = false }
                    } else {
                        textLink("Limpar") { confirming.value = true }
                    }
                }
                .padding(.horizontal, DS.md).padding(.vertical, DS.sm)
            }
        }
    }

    private func row(_ r: ApprovalRecord) -> some View {
        let open = expanded.value.contains(r.id)
        return Button {
            if open { expanded.value.remove(r.id) } else { expanded.value.insert(r.id) }
        } label: {
            HStack(alignment: .top, spacing: DS.sm) {
                Image(systemName: r.allowed ? "checkmark.circle" : "xmark.circle")
                    .foregroundStyle(r.allowed ? Color.workingText : Color.attentionText).frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(r.text ?? L("Texto não guardado: parecia ter uma chave"))
                        .font(r.text == nil ? DS.body : DS.mono).foregroundStyle(r.text == nil ? Color.text2 : Color.primary)
                        .lineLimit(open ? nil : 1).truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(L(r.allowed ? "Aprovado" : "Recusado")) · \(r.tool) · \(r.project) · \(r.date.formatted(date: .abbreviated, time: .shortened))")
                        .font(DS.meta).foregroundStyle(Color.text3).lineLimit(1)
                }
            }
            .padding(.horizontal, DS.md).padding(.vertical, DS.sm)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let text = r.text { Button("Copiar") { ClipboardStore.shared.copy(text) } }
        }
        .accessibilityElement(children: .combine)
    }
}
