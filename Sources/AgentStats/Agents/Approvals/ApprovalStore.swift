import AppKit

/// Os pedidos à espera de resposta no painel. Só recebe com a opção ligada nas Definições.
@MainActor
final class ApprovalStore: ObservableObject {
    static let shared = ApprovalStore()

    @Published private(set) var requests: [ApprovalRequest] = []
    /// Avisa o Monitor, para a sessão passar logo a "precisa de aprovação".
    var onChange: (() -> Void)?
    private var server: ApprovalServer?

    /// A opção está ligada mas a app não consegue receber pedidos.
    @Published private(set) var problem = false
    /// A sessão da notificação em que se carregou: o pedido dela aparece primeiro.
    @Published var spotlight: String?
    private var wanted = false

    /// Os pedidos pela ordem em que se mostram.
    var ordered: [ApprovalRequest] {
        guard let spotlight else { return requests }
        return requests.filter { $0.transcript == spotlight } + requests.filter { $0.transcript != spotlight }
    }

    func setListening(_ on: Bool) {
        wanted = on
        if on { check(); return }
        problem = false
        guard server != nil else { return }
        server?.stop()
        server = nil
        requests = []
        onChange?()
    }

    /// Volta a pôr a app à escuta se for preciso (o socket pode ter sido apagado por uma limpeza).
    /// Os pedidos já abertos não se perdem.
    func check() {
        guard wanted else { return }
        let s = server ?? ApprovalServer(
            onRequest: { r in Task { @MainActor in ApprovalStore.shared.add(r) } },
            onGone: { id in Task { @MainActor in ApprovalStore.shared.remove(id) } })
        let failed = !s.start()
        if !failed || !requests.isEmpty { server = s }
        if problem != failed { problem = failed }
    }

    /// Só os botões do cartão chamam isto. Não há atalho, link nem regra que aprove.
    func answer(_ request: ApprovalRequest, _ decision: ApprovalDecision) {
        guard decision == .deny || request.isReadable else { return }
        // Só fica no registo o que chegou mesmo ao Claude Code: ele pode ter sido respondido antes no terminal.
        server?.answer(request.id, decision) { delivered in
            guard delivered else { return }
            Task { @MainActor in ApprovalLog.shared.add(ApprovalRecord(request, allowed: decision == .allow)) }
        }
        remove(request.id)
    }

    func requests(for session: AgentSession) -> [ApprovalRequest] { requests.filter { $0.transcript == session.id } }

    /// As sessões com um pedido aberto precisam de aprovação, diga o transcript o que disser.
    func marking(_ sessions: [AgentSession]) -> [AgentSession] {
        guard !requests.isEmpty else { return sessions }
        return sessions.map { s in
            guard let r = requests.first(where: { $0.transcript == s.id }) else { return s }
            return AgentSession(id: s.id, kind: s.kind, title: s.title, cwd: s.cwd, model: s.model,
                                state: .needsApproval(r.tool), detail: r.summary, lastActivity: s.lastActivity,
                                subagents: s.subagents, process: s.process)
        }
    }

    private func add(_ r: ApprovalRequest) {
        guard wanted else { return }
        requests.append(r)      // os novos ficam por baixo: nada muda de sítio debaixo do rato
        onChange?()
    }

    private func remove(_ id: UUID) {
        guard requests.contains(where: { $0.id == id }) else { return }
        requests.removeAll { $0.id == id }
        onChange?()
    }

    func loadDemo(_ list: [ApprovalRequest]) {
        requests = list
        problem = true   // só a captura de teste (AGENTSTATS_FAKE_APPROVAL) chega aqui
    }

    /// Ligar dá à app o poder de autorizar comandos: explica-se antes.
    static func confirmTurningOn() -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = L("Aprovar pedidos do Claude Code no painel?")
        alert.informativeText = L("Os botões do painel passam a autorizar comandos e alterações de ficheiros no teu Mac. Cada aprovação vale só para esse pedido, e podes continuar a responder no Claude Code. As regras de recusa que lá tenhas continuam a valer.")
        alert.addButton(withTitle: L("Ligar"))
        alert.addButton(withTitle: L("Cancelar"))
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
