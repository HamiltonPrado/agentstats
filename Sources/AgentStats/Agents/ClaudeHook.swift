import Foundation

/// O hook de `Notification` do Claude Code em `~/.claude/settings.json`: diz ao AgentStats quando um agente
/// pede aprovação ou fica à espera, em vez de o adivinhar pelos processos.
/// Só se mexe nas entradas do AgentStats; o resto do ficheiro fica como estava, a menos da formatação.
enum ClaudeHook {
    enum State: Equatable, Sendable {
        /// Sem `~/.claude`: o Claude Code não está instalado.
        case noClaude
        case off
        case on
        /// Existe, mas aponta para uma app que já não está lá.
        case stale
        /// O ficheiro existe e não é JSON que se perceba: não se lhe toca.
        case unreadable
    }

    enum Failure: Error, Equatable {
        case unreadable, notSaved
    }

    static let marker = "--hook"
    /// O hook que responde a pedidos de autorização (opção à parte, desligada de origem).
    static let permissionMarker = "--hook-permission"
    static let notification = "Notification"
    static let permission = "PermissionRequest"
    /// Quanto tempo um pedido espera no painel, em segundos. Passado isso continua no Claude Code.
    static let permissionTimeout = 3600

    /// Troca o ficheiro de uma vez (nunca fica meio escrito), com o ficheiro novo já nascido com `mode`.
    static func write(_ data: Data, to url: URL, mode: Int16) throws {
        let fm = FileManager.default
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString)")
        guard fm.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: mode]) else {
            throw Failure.notSaved
        }
        guard rename(temp.path, url.path) == 0 else {
            try? fm.removeItem(at: temp)
            throw Failure.notSaved
        }
    }

    static func command(executable: String, marker: String = marker) -> String {
        "'" + executable.replacingOccurrences(of: "'", with: "'\\''") + "' \(marker) 2>/dev/null || true"
    }

    /// Nosso é o comando que corre o executável de uma AgentStats (mesmo com o pacote renomeado) com `--hook`.
    /// Um hook do utilizador que só mencione as duas palavras não é apagado ao desligar.
    static func isOurs(_ command: String) -> Bool {
        guard let exe = executable(in: command) else { return false }
        return exe.hasSuffix("/Contents/MacOS/AgentStats")
    }

    /// O executável a que um comando nosso aponta, com ou sem aspas.
    static func executable(in command: String) -> String? {
        guard let range = command.range(of: " " + marker) else { return nil }
        var path = String(command[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        if path.hasPrefix("'") && path.hasSuffix("'") && path.count >= 2 {
            path = String(path.dropFirst().dropLast()).replacingOccurrences(of: "'\\''", with: "'")
        } else if path.hasPrefix("\"") && path.hasSuffix("\"") && path.count >= 2 {
            path = String(path.dropFirst().dropLast())
        }
        return path
    }

    static func ourCommands(_ settings: [String: Any], event: String = notification) -> [String] {
        let groups = (settings["hooks"] as? [String: Any])?[event] as? [Any] ?? []
        return groups.flatMap { group -> [String] in
            ((group as? [String: Any])?["hooks"] as? [Any] ?? []).compactMap { ($0 as? [String: Any])?["command"] as? String }
        }.filter(isOurs)
    }

    static func state(settings: [String: Any]?, event: String = notification, claudeExists: Bool, exists: (String) -> Bool) -> State {
        guard claudeExists else { return .noClaude }
        guard let settings else { return .off }
        let ours = ourCommands(settings, event: event)
        guard !ours.isEmpty else { return .off }
        return ours.contains { executable(in: $0).map(exists) ?? false } ? .on : .stale
    }

    /// Junta o hook (ou repara um que aponta para outro sítio). As outras entradas ficam.
    static func installing(_ settings: [String: Any], event: String = notification, executable: String) -> [String: Any] {
        var copy = removing(settings, event: event)
        var hooks = copy["hooks"] as? [String: Any] ?? [:]
        var groups = hooks[event] as? [Any] ?? []
        var entry: [String: Any] = ["type": "command", "command": command(executable: executable)]
        if event == permission {
            entry["command"] = command(executable: executable, marker: permissionMarker)
            entry["timeout"] = permissionTimeout
        }
        groups.append(["hooks": [entry]])
        hooks[event] = groups
        copy["hooks"] = hooks
        return copy
    }

    /// Tira só as entradas do AgentStats; grupos e chaves que fiquem vazios saem também.
    static func removing(_ settings: [String: Any], event: String = notification) -> [String: Any] {
        var copy = settings
        guard var hooks = copy["hooks"] as? [String: Any], let groups = hooks[event] as? [Any] else { return copy }
        var kept: [Any] = []
        for group in groups {
            guard var g = group as? [String: Any], let list = g["hooks"] as? [Any] else { kept.append(group); continue }
            let rest = list.filter { !isOurs(($0 as? [String: Any])?["command"] as? String ?? "") }
            if rest.isEmpty && !list.isEmpty { continue }
            g["hooks"] = rest
            kept.append(g)
        }
        if kept.isEmpty { hooks[event] = nil } else { hooks[event] = kept }
        if hooks.isEmpty { copy["hooks"] = nil } else { copy["hooks"] = hooks }
        return copy
    }
}

/// Lê e escreve o ficheiro, com cópia de segurança antes de cada alteração.
@MainActor
final class ClaudeHookStore: ObservableObject {
    struct Environment {
        var claudeDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude")
        var executable = Bundle.main.executablePath ?? "/Applications/AgentStats.app/Contents/MacOS/AgentStats"
        var exists: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static let shared = ClaudeHookStore(environment: Environment())

    @Published private(set) var state: ClaudeHook.State = .off
    /// Aprovar no painel: `.on` só com o hook `PermissionRequest` desta app instalado.
    @Published private(set) var approvals: ClaudeHook.State = .off
    @Published private(set) var message: String?
    /// Liga e desliga a escuta dos pedidos, conforme o que está mesmo no ficheiro.
    var onApprovals: ((Bool) -> Void)?
    private let environment: Environment
    private var demo = false

    init(environment: Environment) {
        self.environment = environment
    }

    private var file: URL { environment.claudeDir.appendingPathComponent("settings.json") }

    /// nil sem ficheiro; Failure se não se perceber.
    private func read() -> Result<[String: Any]?, ClaudeHook.Failure> {
        guard FileManager.default.fileExists(atPath: file.path) else { return .success(nil) }
        guard let data = try? Data(contentsOf: file),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return .failure(.unreadable) }
        return .success(json)
    }

    func refresh() {
        guard !demo else { return }
        let claude = FileManager.default.fileExists(atPath: environment.claudeDir.path)
        switch read() {
        case .failure:
            state = claude ? .unreadable : .noClaude
            approvals = state
        case .success(let json):
            state = ClaudeHook.state(settings: json, claudeExists: claude, exists: environment.exists)
            approvals = ClaudeHook.state(settings: json, event: ClaudeHook.permission, claudeExists: claude, exists: environment.exists)
        }
        onApprovals?(approvals == .on)
        forgetEventsIfOff()
    }

    /// A pasta de eventos é o que diz aos leitores que o hook está ligado. Sem hook (desligado, ou a apontar para
    /// uma app que já não existe) tem de desaparecer, senão a deteção pelos processos nunca mais volta.
    private func forgetEventsIfOff() {
        switch state {
        case .off, .stale, .noClaude:
            try? FileManager.default.removeItem(at: environment.claudeDir.appendingPathComponent("agentstats/events"))
        case .on, .unreadable: break
        }
    }

    func set(_ on: Bool) { set(on, event: ClaudeHook.notification) }

    func setApprovals(_ on: Bool) { set(on, event: ClaudeHook.permission) }

    private func set(_ on: Bool, event: String) {
        guard !demo else { return }
        message = nil
        // Lê outra vez agora: o Claude Code pode ter mudado o ficheiro desde que o ecrã o mostrou.
        guard case .success(let current) = read() else {
            message = "O ~/.claude/settings.json não é JSON válido. Não lhe mexi."
            refresh()
            return
        }
        let before = current ?? [:]
        let after = on ? ClaudeHook.installing(before, event: event, executable: environment.executable)
            : ClaudeHook.removing(before, event: event)
        do {
            try FileManager.default.createDirectory(at: environment.claudeDir, withIntermediateDirectories: true)
            // A cópia é do ficheiro tal como estava, byte a byte, e só o utilizador a lê (pode ter chaves em `env`).
            if current != nil, let original = try? Data(contentsOf: file) {
                try ClaudeHook.write(original, to: environment.claudeDir.appendingPathComponent("settings.json.agentstats-backup"), mode: 0o600)
            }
            let data = try JSONSerialization.data(withJSONObject: after, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            // Num symlink (dotfiles) escreve-se no ficheiro real, e as permissões ficam as que eram.
            let target = file.resolvingSymlinksInPath()
            let mode = ((try? FileManager.default.attributesOfItem(atPath: target.path))?[.posixPermissions] as? NSNumber)?.int16Value ?? 0o644
            try ClaudeHook.write(data, to: target, mode: mode)
        } catch {
            message = "Não consegui gravar o ~/.claude/settings.json."
        }
        refresh()
    }

    func loadDemo() {
        demo = true
        state = .on
        approvals = ProcessInfo.processInfo.environment["AGENTSTATS_FAKE_APPROVAL"] != nil ? .on : .off
    }
}
