import SwiftUI

/// Um pedido do Claude Code, com tudo o que vai correr à vista e os botões por baixo do texto.
struct ApprovalCard: View {
    let request: ApprovalRequest
    let session: AgentSession?
    /// Muda quando a lista muda: os botões voltam a esperar, para um duplo clique não aprovar o pedido seguinte.
    let armKey: [UUID]
    @ObservedObject private var store = ApprovalStore.shared
    @StateObject private var armed = Box(false)

    private var title: String {
        session?.title ?? request.cwd.map { ($0 as NSString).lastPathComponent } ?? "Claude Code"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.sm) {
            HStack(alignment: .top, spacing: DS.md) {
                StateIcon(state: .needsApproval(request.tool))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(DS.title).lineLimit(1)
                    Text(L(AgentState.needsApproval(request.tool).label)).font(DS.body).foregroundStyle(Color.attentionText)
                    if let cwd = request.cwd {
                        Text((cwd as NSString).abbreviatingWithTildeInPath + (request.fromSubagent ? " · " + L("subagente") : ""))
                            .font(DS.meta).foregroundStyle(Color.text3).lineLimit(1).truncationMode(.middle).help(cwd)
                    }
                }
                Spacer(minLength: 0)
                if let session {
                    Button { AppState.controller?.open(session) } label: {
                        Image(systemName: "arrow.up.forward.app").font(DS.body).foregroundStyle(Color.text2)
                            .frame(width: 24, height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(L("Ir para o agente")).accessibilityLabel(L("Ir para o agente"))
                }
            }
            if request.isReadable {
                ForEach(Array(request.fields.enumerated()), id: \.offset) { _, f in
                    VStack(alignment: .leading, spacing: 2) {
                        if f.name != "command" { Text(f.name).font(DS.meta).foregroundStyle(Color.text3) }
                        // Sempre por inteiro: não se aprova o que ficou cortado.
                        Text(f.value).font(DS.mono).foregroundStyle(Color.primary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, DS.sm).padding(.vertical, DS.xs)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: DS.rSmall, style: .continuous).fill(DS.raised))
                    }
                }
                if let claim = request.claim {
                    Text(String(localized: "O Claude diz: \(claim)")).font(DS.meta).foregroundStyle(Color.text2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text("É grande demais para rever aqui. Responde no Claude Code.")
                    .font(DS.body).foregroundStyle(Color.text2).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: DS.sm) {
                Spacer(minLength: DS.sm)
                Button(L("Recusar")) { store.answer(request, .deny) }.fixedSize()
                if request.isReadable {
                    Button(L("Aprovar uma vez")) { store.answer(request, .allow) }.prominentPill().fixedSize()
                }
            }
            .disabled(!armed.value)
        }
        .cardStyle(padding: DS.md, highlight: Palette.attention.opacity(0.5))
        .accessibilityElement(children: .contain)
        .task(id: armKey) {
            armed.value = false
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { armed.value = true }
        }
    }
}
