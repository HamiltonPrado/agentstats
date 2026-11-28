import Foundation
import Testing
@testable import AgentStats

@Suite("Widget do iPhone")
struct WidgetExportTests {
    private let sample = WidgetMetrics(
        updatedAt: Date(timeIntervalSince1970: 1_794_873_600), cpu: 23, memory: 54, temperature: 54, battery: 78, charging: false,
        agentsWorking: 2, agentsNeedYou: 1, agentsOpen: 3, tokensToday: 2_800_000, costToday: 3.39,
        limits: [.init(provider: "Claude", label: "5 horas", usedPercent: 42, resetsAt: Date(timeIntervalSince1970: 1_794_880_000))])

    /// O formato que o script da Scriptable lê: datas ISO 8601 e as chaves com estes nomes.
    @Test func jsonHasTheFieldsTheScriptReads() throws {
        let data = try WidgetExport.encode(sample)
        let j = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["version", "updatedAt", "cpu", "memory", "temperature", "battery", "charging",
                    "agentsWorking", "agentsNeedYou", "agentsOpen", "tokensToday", "costToday", "limits"] {
            #expect(j[key] != nil, "falta \(key)")
        }
        #expect(j["updatedAt"] as? String == "2026-11-17T00:00:00Z")
        let back = try { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return try d.decode(WidgetMetrics.self, from: data) }()
        #expect(back == sample)
    }

    @Test func prefersTheScriptableFolder() {
        #expect(WidgetExport.destination(scriptableExists: true).path.contains("iCloud~dk~simonbs~Scriptable/Documents/AgentStats.json"))
        #expect(WidgetExport.destination(scriptableExists: false).path.hasSuffix("com~apple~CloudDocs/AgentStats/AgentStats.json"))
    }

    /// Sem a opção, nada vai para o iCloud.
    @Test func offByDefault() {
        let old = UserDefaults.standard.object(forKey: WidgetExport.enabledKey)
        UserDefaults.standard.removeObject(forKey: WidgetExport.enabledKey)
        defer { if let old { UserDefaults.standard.set(old, forKey: WidgetExport.enabledKey) } }
        #expect(!WidgetExport.enabled)
    }

    @Test func writesAtomicallyToTheGivenPlace() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("widget-\(UUID().uuidString)/AgentStats.json")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(await WidgetExport.write(sample, to: url))
        #expect(try Data(contentsOf: url) == WidgetExport.encode(sample))
    }

    /// O script que vai para o iPhone lê os mesmos nomes de campos que a app escreve.
    @Test func scriptReadsTheSameFields() throws {
        let script = try String(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Resources/Widget/AgentStats.js"), encoding: .utf8)
        for field in ["updatedAt", "agentsNeedYou", "agentsWorking", "tokensToday", "costToday", "usedPercent", "resetsAt", "\"AgentStats.json\""] {
            #expect(script.contains(field), "o script não usa \(field)")
        }
    }

    /// Uma versão antiga nossa é trocada pela nova; uma que o utilizador mudou fica como está.
    @Test func updatesOnlyUntouchedScripts() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("script-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let bundled = dir.appendingPathComponent("novo.js"), dest = dir.appendingPathComponent("AgentStats.js")
        try Data("versão nova".utf8).write(to: bundled)
        var remembered: String?

        WidgetExport.syncScript(bundled: bundled, dest: dest, lastInstalled: nil) { remembered = $0 }
        #expect(try String(contentsOf: dest, encoding: .utf8) == "versão nova")   // faltava: instala
        #expect(remembered == WidgetExport.sha256(Data("versão nova".utf8)))

        try Data("versão antiga nossa".utf8).write(to: dest)
        WidgetExport.syncScript(bundled: bundled, dest: dest, lastInstalled: WidgetExport.sha256(Data("versão antiga nossa".utf8))) { _ in }
        #expect(try String(contentsOf: dest, encoding: .utf8) == "versão nova")   // era nossa: atualiza

        try Data("mudado pelo utilizador".utf8).write(to: dest)
        WidgetExport.syncScript(bundled: bundled, dest: dest, lastInstalled: WidgetExport.sha256(Data("versão nova".utf8))) { _ in }
        #expect(try String(contentsOf: dest, encoding: .utf8) == "mudado pelo utilizador")   // nunca por cima
    }
}
