import CryptoKit
import Foundation

/// O que o widget do iPhone mostra. Só números: nada de títulos de sessões, pastas ou nomes,
/// porque o ficheiro vive no iCloud Drive.
struct WidgetMetrics: Codable, Equatable, Sendable {
    struct Limit: Codable, Equatable, Sendable {
        var provider: String
        var label: String
        var usedPercent: Double
        var resetsAt: Date?
    }

    var version = 1
    var updatedAt: Date
    /// 0–100
    var cpu: Double
    var memory: Double
    var temperature: Double?
    var battery: Double?
    var charging: Bool?
    var agentsWorking: Int
    var agentsNeedYou: Int
    var agentsOpen: Int
    var tokensToday: Int
    var costToday: Double
    var limits: [Limit]
}

/// Escreve as métricas num ficheiro no iCloud, de minuto a minuto, para um widget da app Scriptable no iPhone.
/// Desligado por omissão (Definições → Geral).
enum WidgetExport {
    static let enabledKey = "widget.export"
    static let fileName = "AgentStats.json"
    static let interval: TimeInterval = 60

    static var enabled: Bool { Pref.bool(enabledKey, false) }

    private static let mobileDocuments = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Mobile Documents")
    /// A pasta da Scriptable no iCloud: daí o script lê sem configurar nada no iPhone.
    static let scriptableFolder = mobileDocuments.appendingPathComponent("iCloud~dk~simonbs~Scriptable/Documents")
    /// Sem a Scriptable no iCloud ainda, vai para o iCloud Drive (no iPhone liga-se com um "File Bookmark").
    static let driveFolder = mobileDocuments.appendingPathComponent("com~apple~CloudDocs/AgentStats")

    static var iCloudAvailable: Bool {
        FileManager.default.fileExists(atPath: mobileDocuments.appendingPathComponent("com~apple~CloudDocs").path)
    }

    /// Onde escreve: na pasta da Scriptable, se existir; senão no iCloud Drive.
    static func destination(scriptableExists: Bool = FileManager.default.fileExists(atPath: scriptableFolder.path)) -> URL {
        (scriptableExists ? scriptableFolder : driveFolder).appendingPathComponent(fileName)
    }

    @MainActor
    static func metrics(from m: Monitor, now: Date = Date()) -> WidgetMetrics {
        let limits = [m.claudeLimits?.current(now: now), m.usage.codexLimits?.current(now: now)]
            .compactMap { $0 }
            .flatMap { l in l.windows.map { Limit(provider: l.provider.rawValue, label: $0.label, usedPercent: $0.usedPercent, resetsAt: $0.resetsAt) } }
        return WidgetMetrics(
            updatedAt: now,
            cpu: (m.cpu.total * 100).rounded(),
            memory: (m.memory.usage * 100).rounded(),
            temperature: m.temps?.cpuMax.map { $0.rounded() },
            battery: m.battery.map { ($0.percent * 100).rounded() },
            charging: m.battery.map { $0.isCharging || $0.externalPower },
            agentsWorking: m.workingCount,
            agentsNeedYou: m.needsAttentionCount,
            agentsOpen: m.liveAgentCount,
            tokensToday: m.usage.todayTotal.total,
            costToday: (m.usage.todayCost * 100).rounded() / 100,
            limits: limits)
    }

    typealias Limit = WidgetMetrics.Limit

    static func encode(_ metrics: WidgetMetrics) throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return try e.encode(metrics)
    }

    /// De uma vez (o iPhone nunca lê um ficheiro a meio), numa thread própria: o iCloud pode demorar.
    static func write(_ metrics: WidgetMetrics, to url: URL = destination()) async -> Bool {
        guard let data = try? encode(metrics) else { return false }
        return await Blocking.run(qos: .utility) {
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
                return true
            } catch {
                Log.readers.error("Widget: não consegui gravar as métricas")
                return false
            }
        }
    }

    /// O script do widget, que vem dentro da app.
    static var bundledScript: URL? { Bundle.main.url(forResource: "AgentStats", withExtension: "js") }

    /// Põe o script ao lado das métricas: na pasta da Scriptable aparece sozinho na app do iPhone;
    /// no iCloud Drive abre-se na app Ficheiros e partilha-se para a Scriptable.
    @discardableResult
    static func installScript(from source: URL? = bundledScript,
                              scriptableExists: Bool = FileManager.default.fileExists(atPath: scriptableFolder.path)) -> URL? {
        guard let source, let data = try? Data(contentsOf: source) else { return nil }
        let folder = scriptableExists ? scriptableFolder : driveFolder
        let dest = folder.appendingPathComponent("AgentStats.js")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
            return dest
        } catch {
            return nil
        }
    }

    /// As versões do script que a app já pôs no iCloud. Uma cópia igual a uma delas não foi mexida pelo
    /// utilizador, por isso pode ser trocada pela nova; qualquer outra fica como está.
    static let previousScriptHashes: Set<String> = [
        "075fdfd49c792b6790c6b9f3e5ba4e32490d6b6d6564a0589b9d927a79ff3fbc",   // 1.21
        "c0d8f37e3bfcaf39255c992a8a18665a80f5e1707c859d878f1c073cbc77f854",   // 1.21, primeiro redesenho
    ]
    static let scriptHashKey = "widget.scriptHash"

    static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Põe o script se faltar, e atualiza-o quando a app traz uma versão nova, mas só se o que lá está
    /// for uma versão nossa sem mudanças: nunca escreve por cima do que o utilizador mudou.
    /// Também chega à pasta da Scriptable se ela aparecer no iCloud depois de se ligar a opção.
    static func syncScript(bundled: URL? = bundledScript, dest: URL = scriptDestination(), lastInstalled: String? = Pref.string(scriptHashKey),
                           remember: (String) -> Void = { Pref.set($0, scriptHashKey) }) {
        guard let bundled, let fresh = try? Data(contentsOf: bundled) else { return }
        if let current = try? Data(contentsOf: dest) {
            let hash = sha256(current)
            guard hash != sha256(fresh), previousScriptHashes.contains(hash) || hash == lastInstalled else { return }
        }
        do {
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fresh.write(to: dest, options: .atomic)
            remember(sha256(fresh))
        } catch {
            Log.readers.error("Widget: não consegui pôr o script no iCloud")
        }
    }

    static func scriptDestination(scriptableExists: Bool = FileManager.default.fileExists(atPath: scriptableFolder.path)) -> URL {
        (scriptableExists ? scriptableFolder : driveFolder).appendingPathComponent("AgentStats.js")
    }

    /// Desligar apaga o ficheiro: nada fica no iCloud sem o utilizador querer.
    static func remove() {
        for folder in [scriptableFolder, driveFolder] {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(fileName))
        }
    }
}
