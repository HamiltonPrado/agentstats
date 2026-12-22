import Foundation

/// Uma decisão tomada no painel.
struct ApprovalRecord: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let date: Date
    let allowed: Bool
    let tool: String
    let project: String
    /// O que se aprovou ou recusou. nil quando parecia ter uma chave ou password: não se guarda.
    let text: String?

    init(_ request: ApprovalRequest, allowed: Bool, now: Date = Date()) {
        id = request.id
        date = now
        self.allowed = allowed
        tool = request.tool
        project = request.cwd.map { ($0 as NSString).lastPathComponent } ?? "—"
        let whole = request.fields.map { $0.name == "command" ? $0.value : "\($0.name): \($0.value)" }.joined(separator: "\n")
        if !ClipboardRules.shouldKeep(whole) {
            text = nil
        } else {
            // Só os recusados podem passar daqui: um pedido maior não se aprova no painel.
            let limit = ApprovalRequest.maxReadable + 200
            text = whole.count > limit ? String(whole.prefix(limit)) + "…" : whole
        }
    }

    static let maxRecords = 200
    static let retention: TimeInterval = 30 * 86_400

    /// O mais recente primeiro; no máximo 200 e 30 dias.
    static func pruned(_ records: [ApprovalRecord], now: Date) -> [ApprovalRecord] {
        Array(records.filter { now.timeIntervalSince($0.date) < retention }.sorted { $0.date > $1.date }.prefix(maxRecords))
    }
}

/// O registo das decisões, num ficheiro só do utilizador (0600), neste Mac e fora do Time Machine.
@MainActor
final class ApprovalLog: ObservableObject {
    static let shared = ApprovalLog(url: AppPaths.support("approvals.json"))

    @Published private(set) var records: [ApprovalRecord] = []
    /// A última gravação falhou: diz-se nas Definições, para ninguém contar com um registo que não existe.
    @Published private(set) var saveFailed = false
    private let url: URL?

    init(url: URL?, now: Date = Date()) {
        self.url = url
        guard let url else { return }
        switch PrivateFile.load([ApprovalRecord].self, from: url) {
        case .value(let r):
            records = ApprovalRecord.pruned(r, now: now)
            if records.count != r.count { save() }
        case .missing: break
        case .unreadable:
            // Fica ao lado, em vez de ser apagado pela próxima gravação.
            _ = rename(url.path, url.path + ".damaged")
        }
    }

    func add(_ record: ApprovalRecord, now: Date = Date()) {
        records = ApprovalRecord.pruned([record] + records, now: now)
        save()
    }

    func clear() {
        records = []
        save()
    }

    private func save() {
        guard let url, !demo else { return }
        saveFailed = !PrivateFile.save(records, to: url, backup: false)
    }

    private var demo = false
    func loadDemo(_ list: [ApprovalRecord]) {
        demo = true
        records = list
    }
}
