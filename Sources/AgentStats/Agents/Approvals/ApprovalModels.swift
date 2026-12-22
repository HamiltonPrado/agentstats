import Foundation

/// Um pedido de autorização do Claude Code, à espera de resposta (hook `PermissionRequest`).
struct ApprovalRequest: Identifiable, Sendable, Equatable {
    struct Field: Equatable, Sendable {
        let name: String
        let value: String
    }

    let id: UUID
    /// O transcript, que é também o id da sessão no painel.
    let transcript: String
    let cwd: String?
    let tool: String
    /// O que a ferramenta vai fazer: o comando, o ficheiro… por esta ordem, sem faltar nada.
    let fields: [Field]
    /// O que o Claude diz que o comando faz. É dele, não é verificado: mostra-se à parte.
    let claim: String?
    let fromSubagent: Bool
    let date: Date

    /// Acima disto não se aprova no painel: nunca se aprova o que não se consegue ler por inteiro.
    static let maxReadable = 4_000
    var isReadable: Bool { fields.reduce(0) { $0 + $1.name.count + $1.value.count } <= Self.maxReadable }

    /// O resumo de uma linha (cartão da sessão, notificação).
    var summary: String { fields.first?.value ?? tool }

    /// Ferramentas que se respondem no agente: uma pergunta ou um plano precisam de mais do que sim ou não.
    static let answeredInTheAgent: Set<String> = ["AskUserQuestion", "ExitPlanMode"]

    /// Lê o JSON que o Claude Code dá ao hook. nil se não for um pedido que se possa responder aqui.
    static func parse(_ data: Data, id: UUID = UUID(), now: Date = Date()) -> ApprovalRequest? {
        guard let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              j["hook_event_name"] as? String == "PermissionRequest",
              let tool = j["tool_name"] as? String, !tool.isEmpty, !answeredInTheAgent.contains(tool),
              let transcript = j["transcript_path"] as? String,
              let input = j["tool_input"] as? [String: Any] else { return nil }
        let isCommand = input["command"] is String
        var fields: [Field] = []
        // O que mais conta primeiro; o resto por ordem alfabética, sem esconder nenhum campo.
        let first = ["command", "file_path", "notebook_path", "url", "old_string", "new_string", "content"]
        let keys = first.filter { input[$0] != nil } + input.keys.filter { !first.contains($0) }.sorted()
        for key in keys where !(isCommand && key == "description") {
            fields.append(Field(name: revealed(key), value: revealed(text(input[key]!))))
        }
        return ApprovalRequest(id: id, transcript: transcript, cwd: j["cwd"] as? String, tool: revealed(tool), fields: fields,
                               claim: isCommand ? (input["description"] as? String).map(revealed) : nil,
                               fromSubagent: j["agent_id"] is String, date: now)
    }

    private static func text(_ value: Any) -> String {
        if let s = value as? String { return s }
        if let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) {
            return String(decoding: data, as: UTF8.self)
        }
        return String(describing: value)
    }

    /// Mostra o que não se vê: um carácter invisível ou que troca a ordem do texto podia fazer
    /// um comando parecer outro. Só as mudanças de linha e os tabs ficam como estão.
    static func revealed(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for u in s.unicodeScalars {
            let hidden: Bool
            switch u.properties.generalCategory {
            case .control: hidden = u != "\n" && u != "\t"
            case .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned, .surrogate: hidden = true
            case .spaceSeparator: hidden = u != " "
            default: hidden = u.properties.isDefaultIgnorableCodePoint
            }
            if hidden { out.append(contentsOf: "⟨U+\(String(u.value, radix: 16, uppercase: true))⟩".unicodeScalars) } else { out.append(u) }
        }
        return String(out)
    }
}

enum ApprovalDecision: String, Sendable {
    case allow, deny

    /// A resposta no formato do Claude Code. Vale só para este pedido: nunca cria regras permanentes.
    var hookOutput: Data {
        var decision: [String: Any] = ["behavior": rawValue]
        if self == .deny {
            decision["message"] = "The user declined this request in the AgentStats panel. Do not retry it or work around it; ask them what to do instead."
        }
        let out: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
        return (try? JSONSerialization.data(withJSONObject: out, options: .sortedKeys)) ?? Data()
    }
}

/// Descobre se um pedido já foi respondido no próprio agente. O Claude Code não avisa o hook quando se aprova no terminal.
enum ApprovalWatch {
    /// Os ids dos pedidos a esta ferramenta, com estes dados, que já têm resultado no transcript.
    static func resolvedIDs(transcript: Data, tool: String, input: [String: Any]) -> Set<String> {
        var asked = Set<String>(), done = Set<String>()
        for line in transcript.split(separator: UInt8(ascii: "\n")) {
            guard let j = (try? JSONSerialization.jsonObject(with: Data(line))) as? [String: Any],
                  let content = (j["message"] as? [String: Any])?["content"] as? [[String: Any]] else { continue }
            for block in content {
                switch block["type"] as? String {
                case "tool_use":
                    if block["name"] as? String == tool, let id = block["id"] as? String,
                       let i = block["input"] as? [String: Any], NSDictionary(dictionary: i).isEqual(to: input) { asked.insert(id) }
                case "tool_result":
                    if let id = block["tool_use_id"] as? String { done.insert(id) }
                default: break
                }
            }
        }
        return asked.intersection(done)
    }

    /// Uma shell nova por baixo do Claude Code a correr este comando: foi aprovado no terminal.
    static func runs(_ command: String, in arguments: String) -> Bool {
        let wanted = squeezed(command)
        return !wanted.isEmpty && squeezed(arguments).contains(wanted)
    }

    private static func squeezed(_ s: String) -> String {
        String(s.unicodeScalars.filter { !"'\"\\".unicodeScalars.contains($0) && !$0.properties.isWhitespace })
    }

    /// `claude -p` sem ninguém para responder: esperar por ti deixava uma tarefa automática parada.
    static func isHeadless(_ arguments: [String]) -> Bool {
        (arguments.contains("-p") || arguments.contains("--print"))
            && !arguments.contains { $0.hasPrefix("--permission-prompt-tool") }
    }
}
