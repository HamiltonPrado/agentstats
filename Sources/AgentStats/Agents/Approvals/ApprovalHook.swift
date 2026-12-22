import Foundation

/// Modo `--hook-permission`: o Claude Code corre isto quando mostra um pedido de autorização.
/// O pedido continua no terminal ao mesmo tempo; ganha a primeira resposta. Em qualquer dúvida (app fechada,
/// assinatura diferente, dados que não se percebem) sai sem escrever nada e a decisão fica no agente.
enum ApprovalHook {
    static func run() {
        let stdin = FileHandle.standardInput.readDataToEndOfFile()
        guard stdin.count < ApprovalChannel.maxMessage, ApprovalRequest.parse(stdin) != nil,
              let j = (try? JSONSerialization.jsonObject(with: stdin)) as? [String: Any] else { return }
        let shell = getppid()                       // o `sh -c` do hook; por cima dele está o Claude Code
        let agent = parent(of: shell)
        if let agent, let args = ProcessReader.argumentList(of: Int(agent)), ApprovalWatch.isHeadless(args) { return }

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }
        defer { close(fd) }
        ApprovalChannel.quiet(fd)
        guard ApprovalChannel.withAddress(ApprovalChannel.path, { connect(fd, $0, $1) }) == 0,
              ApprovalChannel.peerIsAgentStats(fd) else { return }

        let watch = Watch(json: j, agent: agent)
        // Uma linha só: JSON sem quebras.
        guard let line = try? JSONSerialization.data(withJSONObject: j),
              ApprovalChannel.send(line + Data("\n".utf8), to: fd) else { return }
        if let decision = wait(fd, shell: shell, watch: watch) {
            FileHandle.standardOutput.write(decision.hookOutput)
        }
    }

    private static func wait(_ fd: Int32, shell: pid_t, watch: Watch) -> ApprovalDecision? {
        var reply = Data()
        while true {
            var p = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let ready = poll(&p, 1, 700)
            if ready < 0 && errno != EINTR { return nil }
            if ready > 0 {
                var chunk = [UInt8](repeating: 0, count: 64)
                let n = read(fd, &chunk, chunk.count)
                guard n > 0 else { return nil }      // a app fechou ou desligou a opção
                reply.append(contentsOf: chunk[0..<n])
                if reply.last == UInt8(ascii: "\n") {
                    return ApprovalDecision(rawValue: String(decoding: reply.dropLast(), as: UTF8.self))
                }
                if reply.count > 64 { return nil }
                continue
            }
            // Recusado no terminal, tempo esgotado ou sessão fechada: o `sh` morre e este processo fica órfão.
            if getppid() != shell || watch.answeredElsewhere() { return nil }
        }
    }

    private static func parent(of pid: pid_t) -> pid_t? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size, info.pbi_ppid > 1 else { return nil }
        return pid_t(info.pbi_ppid)
    }

    /// Vê se o pedido já foi aprovado no terminal.
    private final class Watch {
        private let tool: String
        private let input: [String: Any]
        private let agent: pid_t?
        private let transcript: URL
        private let known: Set<String>
        private var children: Set<pid_t>
        private var size: UInt64 = 0

        init(json: [String: Any], agent: pid_t?) {
            tool = json["tool_name"] as? String ?? ""
            input = json["tool_input"] as? [String: Any] ?? [:]
            self.agent = agent
            let main = URL(fileURLWithPath: json["transcript_path"] as? String ?? "/dev/null")
            // Um subagente escreve no seu próprio transcript.
            if let id = json["agent_id"] as? String, !id.contains("/") {
                transcript = main.deletingPathExtension().appendingPathComponent("subagents/agent-\(id).jsonl")
            } else {
                transcript = main
            }
            children = Set(agent.map(Self.children) ?? [])
            // Um comando igual, já respondido antes, não conta como resposta a este.
            known = ApprovalWatch.resolvedIDs(transcript: Self.tail(transcript), tool: tool, input: input)
        }

        func answeredElsewhere() -> Bool {
            if let agent, let command = input["command"] as? String {
                let now = Set(Self.children(agent))
                for pid in now.subtracting(children) {
                    if let args = ProcessReader.arguments(of: Int(pid)), ApprovalWatch.runs(command, in: args) { return true }
                }
                children = now
            }
            let current = (try? FileManager.default.attributesOfItem(atPath: transcript.path)[.size] as? NSNumber)?.uint64Value ?? 0
            guard current != size else { return false }
            size = current
            return !ApprovalWatch.resolvedIDs(transcript: Self.tail(transcript), tool: tool, input: input).subtracting(known).isEmpty
        }

        private static func children(_ pid: pid_t) -> [pid_t] {
            var pids = [pid_t](repeating: 0, count: 512)
            let n = proc_listchildpids(pid, &pids, Int32(pids.count * MemoryLayout<pid_t>.size))
            return n > 0 ? Array(pids.prefix(Int(n))) : []
        }

        /// O último megabyte chega: o pedido acabou de ser escrito.
        private static func tail(_ url: URL) -> Data {
            guard let h = try? FileHandle(forReadingFrom: url) else { return Data() }
            defer { try? h.close() }
            let end = (try? h.seekToEnd()) ?? 0
            try? h.seek(toOffset: end > 1_000_000 ? end - 1_000_000 : 0)
            return (try? h.readToEnd()) ?? Data()
        }
    }
}
