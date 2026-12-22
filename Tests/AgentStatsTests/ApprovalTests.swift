import Foundation
import Testing
@testable import AgentStats

@Suite struct PanelApprovalTests {
    private func payload(_ tool: String, _ input: [String: Any], extra: [String: Any] = [:]) -> Data {
        var j: [String: Any] = ["hook_event_name": "PermissionRequest", "tool_name": tool, "tool_input": input,
                                "transcript_path": "/tmp/s.jsonl", "cwd": "/tmp"]
        j.merge(extra) { _, b in b }
        return try! JSONSerialization.data(withJSONObject: j)
    }

    @Test func showsEveryFieldWithTheCommandFirstAndTheClaimApart() throws {
        let r = try #require(ApprovalRequest.parse(payload("Bash", ["command": "ls", "description": "Safe", "dangerouslyDisableSandbox": true])))
        #expect(r.fields.first == .init(name: "command", value: "ls"))
        #expect(r.fields.contains { $0.name == "dangerouslyDisableSandbox" })
        #expect(!r.fields.contains { $0.name == "description" })
        #expect(r.claim == "Safe")
        // Fora dos comandos a descrição é um dado como os outros: não desaparece
        let m = try #require(ApprovalRequest.parse(payload("mcp__x__y", ["description": "d", "n": ["a": 1]])))
        #expect(m.fields.map(\.name) == ["description", "n"])
    }

    @Test func revealsCharactersThatDisguiseACommand() {
        #expect(ApprovalRequest.revealed("rm \u{202E}txt\u{200B}\u{1B}[2K\r") == "rm ⟨U+202E⟩txt⟨U+200B⟩⟨U+1B⟩[2K⟨U+D⟩")
        #expect(ApprovalRequest.revealed("a\u{00A0}b") == "a⟨U+A0⟩b")
        #expect(ApprovalRequest.revealed("olá\n\tção") == "olá\n\tção")
    }

    @Test func questionsPlansAndOtherEventsStayInTheAgent() {
        #expect(ApprovalRequest.parse(payload("AskUserQuestion", [:])) == nil)
        #expect(ApprovalRequest.parse(payload("ExitPlanMode", [:])) == nil)
        #expect(ApprovalRequest.parse(payload("Bash", ["command": "ls"], extra: ["hook_event_name": "PreToolUse"])) == nil)
        #expect(ApprovalRequest.parse(Data("lixo".utf8)) == nil)
    }

    @Test func tooLongToReadCannotBeApproved() throws {
        let r = try #require(ApprovalRequest.parse(payload("Write", ["content": String(repeating: "a", count: 5_000)])))
        #expect(!r.isReadable)
    }

    @Test func decisionsNeverCarryPermanentRules() throws {
        for d in [ApprovalDecision.allow, .deny] {
            let j = try #require(JSONSerialization.jsonObject(with: d.hookOutput) as? [String: Any])
            let out = try #require(j["hookSpecificOutput"] as? [String: Any])
            let decision = try #require(out["decision"] as? [String: Any])
            #expect(out["hookEventName"] as? String == "PermissionRequest")
            #expect(decision["behavior"] as? String == d.rawValue)
            #expect(decision["updatedPermissions"] == nil && decision["updatedInput"] == nil)
        }
    }

    @Test func noticesAnAnswerGivenInTheTerminal() {
        func use(_ id: String, _ c: String) -> String { #"{"message":{"content":[{"type":"tool_use","id":"\#(id)","name":"Bash","input":{"command":"\#(c)"}}]}}"# }
        func result(_ id: String) -> String { #"{"message":{"content":[{"type":"tool_result","tool_use_id":"\#(id)"}]}}"# }
        func ids(_ lines: [String]) -> Set<String> {
            ApprovalWatch.resolvedIDs(transcript: Data(lines.joined(separator: "\n").utf8), tool: "Bash", input: ["command": "ls"])
        }
        #expect(ids([use("1", "ls"), result("1"), use("2", "ls")]) == ["1"])
        #expect(ids([use("1", "ls"), result("1"), use("2", "ls"), result("2")]) == ["1", "2"])
        #expect(ids([use("3", "pwd"), result("3")]).isEmpty)
        #expect(ApprovalWatch.runs("echo 'a b' && ls", in: #"/bin/zsh -c source x && eval 'echo '\''a b'\'' && ls'"#))
        #expect(!ApprovalWatch.runs("npm ci", in: "/bin/sh -c '/Applications/AgentStats.app' --hook"))
        #expect(!ApprovalWatch.runs("", in: "zsh"))
    }

    @Test func headlessRunsAreNotHeldUp() {
        #expect(ApprovalWatch.isHeadless(["claude", "-p", "olá"]))
        #expect(!ApprovalWatch.isHeadless(["claude", "olá -p"]))
        #expect(!ApprovalWatch.isHeadless(["claude", "-p", "--permission-prompt-tool", "stdio"]))
    }

    @Test func theTwoHooksAreIndependent() {
        let exe = "/Applications/AgentStats.app/Contents/MacOS/AgentStats"
        let both = ClaudeHook.installing(ClaudeHook.installing([:], executable: exe), event: ClaudeHook.permission, executable: exe)
        #expect(ClaudeHook.state(settings: both, event: ClaudeHook.permission, claudeExists: true, exists: { _ in true }) == .on)
        #expect(ClaudeHook.ourCommands(both, event: ClaudeHook.permission).first?.contains("--hook-permission") == true)
        let off = ClaudeHook.removing(both, event: ClaudeHook.permission)
        #expect(ClaudeHook.state(settings: off, claudeExists: true, exists: { _ in true }) == .on)
        #expect((off["hooks"] as? [String: Any])?["PermissionRequest"] == nil)
        // Desligada de origem: ligar os avisos não liga as aprovações
        #expect(ClaudeHook.ourCommands(ClaudeHook.installing([:], executable: exe), event: ClaudeHook.permission).isEmpty)
    }

    private final class Seen: @unchecked Sendable {
        private let lock = NSLock()
        private var asked: [ApprovalRequest] = [], gone: [UUID] = []
        func ask(_ r: ApprovalRequest) { lock.withLock { asked.append(r) } }
        func left(_ id: UUID) { lock.withLock { gone.append(id) } }
        var requests: [ApprovalRequest] { lock.withLock { asked } }
        var ended: [UUID] { lock.withLock { gone } }
    }

    private func dial(_ path: String) -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        ApprovalChannel.quiet(fd)
        var t = timeval(tv_sec: 3, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        #expect(ApprovalChannel.withAddress(path, { connect(fd, $0, $1) }) == 0)
        return fd
    }

    private func until(_ ok: () -> Bool) async { for _ in 0..<100 where !ok() { try? await Task.sleep(for: .milliseconds(20)) } }

    @Test func eachAnswerGoesOnlyToItsRequestAndClosingWithdrawsIt() async throws {
        let path = "/tmp/as-\(UUID().uuidString.prefix(8)).sock"
        let seen = Seen()
        let server = ApprovalServer(path: path, trusted: { _ in true }, onRequest: { seen.ask($0) }, onGone: { seen.left($0) })
        #expect(server.start())
        defer { server.stop() }
        #expect((try FileManager.default.attributesOfItem(atPath: path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let a = dial(path), b = dial(path)
        defer { close(a) }
        #expect(ApprovalChannel.send(payload("Bash", ["command": "um"]) + Data("\n".utf8), to: a))
        await until { seen.requests.count == 1 }
        #expect(ApprovalChannel.send(payload("Bash", ["command": "dois"]) + Data("\n".utf8), to: b))
        await until { seen.requests.count == 2 }
        let first = try #require(seen.requests.first { $0.summary == "um" }), second = try #require(seen.requests.first { $0.summary == "dois" })
        close(b)
        await until { seen.ended.contains(second.id) }
        #expect(seen.ended == [second.id])
        server.answer(first.id, .deny)
        var buf = [UInt8](repeating: 0, count: 16)
        let n = read(a, &buf, 16)
        #expect(n > 0 && String(decoding: buf.prefix(max(n, 0)), as: UTF8.self) == "deny\n")
    }

    @Test func strangersAreTurnedAway() async {
        let path = "/tmp/as-\(UUID().uuidString.prefix(8)).sock"
        let seen = Seen()
        let server = ApprovalServer(path: path, trusted: { _ in false }, onRequest: { seen.ask($0) }, onGone: { _ in })
        #expect(server.start())
        defer { server.stop() }
        let fd = dial(path)
        defer { close(fd) }
        _ = ApprovalChannel.send(payload("Bash", ["command": "x"]) + Data("\n".utf8), to: fd)
        var buf = [UInt8](repeating: 0, count: 8)
        #expect(read(fd, &buf, 8) <= 0)
        #expect(seen.requests.isEmpty)
    }

    @Test func theServerComesBackWhenItsSocketIsDeletedAndKeepsOpenRequests() async throws {
        let path = "/tmp/as-\(UUID().uuidString.prefix(8)).sock"
        let seen = Seen()
        let server = ApprovalServer(path: path, trusted: { _ in true }, onRequest: { seen.ask($0) }, onGone: { seen.left($0) })
        #expect(server.start())
        defer { server.stop() }
        let old = dial(path)
        defer { close(old) }
        #expect(ApprovalChannel.send(payload("Bash", ["command": "antes"]) + Data("\n".utf8), to: old))
        await until { seen.requests.count == 1 }
        try FileManager.default.removeItem(atPath: path)
        #expect(server.start())
        let new = dial(path)
        close(new)
        #expect(seen.ended.isEmpty)
        let request = try #require(seen.requests.first)
        let sent = await withCheckedContinuation { c in server.answer(request.id, .allow) { c.resume(returning: $0) } }
        #expect(sent)
        // Já respondido: a segunda resposta não chega a lado nenhum, e não vai para o registo
        let again = await withCheckedContinuation { c in server.answer(request.id, .allow) { c.resume(returning: $0) } }
        #expect(!again)
    }

    @Test func startFailsWhenThePathCannotBeUsed() {
        let server = ApprovalServer(path: "/dev/null/x.sock", trusted: { _ in true }, onRequest: { _ in }, onGone: { _ in })
        #expect(!server.start())
    }

    @Test @MainActor func theLogKeepsDecisionsPrivatelyWithoutKeys() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("log-\(UUID().uuidString)/approvals.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let plain = try #require(ApprovalRequest.parse(payload("Bash", ["command": "npm ci", "timeout": 5])))
        let secret = try #require(ApprovalRequest.parse(payload("Bash", ["command": "curl -H sk-" + String(repeating: "a", count: 30)])))
        let log = ApprovalLog(url: url)
        log.add(ApprovalRecord(plain, allowed: true))
        log.add(ApprovalRecord(secret, allowed: false))
        #expect(!log.saveFailed)
        let back = ApprovalLog(url: url).records
        #expect(back.map(\.allowed) == [false, true])
        #expect(back[0].text == nil)
        #expect(back[1].text == "npm ci\ntimeout: 5")
        #expect((try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        #expect(!String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("sk-"))
        log.clear()
        #expect(ApprovalLog(url: url).records.isEmpty)
        // Um ficheiro estragado fica de lado, não se perde
        try Data("lixo".utf8).write(to: url)
        #expect(ApprovalLog(url: url).records.isEmpty)
        #expect(FileManager.default.fileExists(atPath: url.path + ".damaged"))
    }

    @Test func theLogForgetsOldDecisions() throws {
        let r = try #require(ApprovalRequest.parse(payload("Bash", ["command": "ls"])))
        let now = Date()
        let old = ApprovalRecord(r, allowed: true, now: now.addingTimeInterval(-31 * 86_400))
        let many = (0..<250).map { ApprovalRecord(r, allowed: true, now: now.addingTimeInterval(-Double($0))) }
        let kept = ApprovalRecord.pruned(many + [old], now: now)
        #expect(kept.count == ApprovalRecord.maxRecords && !kept.contains(old))
    }
}
