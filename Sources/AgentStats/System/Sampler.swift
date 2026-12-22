import Foundation

/// O que ler numa volta de amostragem (as partes caras não precisam de correr sempre).
struct SampleRequest: Sendable {
    var temps: Bool
    var battery: Bool
    var agents: Bool
    var usage: Bool
    var energy: Bool
    /// A GPU está à vista: ler várias vezes por segundo e dar a média.
    var gpuContinuous = false
    var disabled: Set<String>
}

/// Processos e agentes de uma volta.
struct AgentsSample: Sendable {
    var topCPU: [ProcSample]
    var topMemory: [ProcSample]
    var agents: [AgentProcess]
    var sessions: [AgentSession]
}

/// Resultado imutável de uma volta: atravessa do `Sampler` para o main actor como valor.
struct Sample: Sendable {
    /// Os segundos que as taxas (CPU, rede, disco, GPU) medem. Zero: são as da volta anterior.
    var interval: Double
    var cpu: CPUSample
    var memory: MemorySample
    var network: NetworkSample
    var disk: DiskSample
    var gpu: Double?
    var temps: TemperatureSample?
    var battery: BatterySample?
    var agents: AgentsSample?
    var usage: UsageSnapshot?
    var energy: [AppEnergy]?
}

/// Dono de todos os leitores. Os leitores são classes com estado (valores anteriores para calcular
/// taxas, caches), por isso vivem isolados neste ator: só uma volta corre de cada vez, fora do main thread,
/// e o compilador garante que nada mais lhes toca.
actor Sampler {
    private let cpuReader = CPUReader()
    private let netReader = NetworkReader()
    private let diskReader = DiskReader()
    private let tempReader = TemperatureReader()
    private let procSampler = ProcessSampler()
    private let agentReader = AgentReader()
    private let codexReader = CodexReader()
    private let antigravityReader = AntigravityReader()
    private let otherAIsReader = OtherAIsReader()
    private let copilotReader = CopilotReader()
    private let cursorReader = CursorReader()
    private let openCodeReader = OpenCodeReader()
    private let usageTracker = UsageTracker()
    private let energyReader = EnergyReader()
    private let gpuSampler = GPUSampler()

    private struct Rates {
        var cpu: CPUSample
        var network: NetworkSample
        var disk: DiskSample
        var gpu: Double?
    }
    private var lastRates: (at: ContinuousClock.Instant, rates: Rates)?
    /// Abaixo disto uma taxa é sobretudo ruído: abrir o painel logo a seguir a uma amostra dava picos falsos.
    static let minimumInterval = 0.5

    private func rates(_ r: SampleRequest) -> (Rates, interval: Double) {
        let now = ContinuousClock.now
        let elapsed = lastRates.map { Double($0.at.duration(to: now) / .seconds(1)) }
        if let lastRates, let elapsed, elapsed < Self.minimumInterval { return (lastRates.rates, 0) }
        let new = Rates(cpu: cpuReader.read(), network: netReader.read(),
                        disk: r.disabled.contains("disk") ? DiskSample() : diskReader.read(),
                        gpu: r.disabled.contains("gpu") ? nil : gpuSampler.average(continuous: r.gpuContinuous))
        lastRates = (now, new)
        return (new, elapsed ?? 0)   // a primeira leitura só serve de ponto de partida
    }

    func sample(_ r: SampleRequest) -> Sample {
        let off = r.disabled
        let (rates, interval) = rates(r)
        var s = Sample(
            interval: interval,
            cpu: rates.cpu,
            memory: MemoryReader.read(),
            network: rates.network,
            disk: rates.disk,
            gpu: rates.gpu,
            temps: r.temps ? tempReader.read() : nil,
            battery: r.battery ? BatteryReader.read() : nil
        )
        if r.agents && !off.contains("procs") {
            let procs = procSampler.read()
            let agents = agentReader.agentProcesses(from: procs)
            let baseSessions = agentReader.sessions(processes: agents) +
                               codexReader.sessions() +
                               antigravityReader.sessions(processes: agents) +
                               copilotReader.sessions() + cursorReader.sessions() + openCodeReader.sessions()
            // Copilot, OpenCode e Cursor já têm sessões vindas dos ficheiros: o processo vivo na mesma
            // pasta não aparece outra vez como sessão genérica.
            let fileKinds = ["Copilot": "Copilot", "OpenCode": "OpenCode", "Cursor Agent": "Cursor"]
            let otherSessions = otherAIsReader.sessions(processes: agents, existingSessions: baseSessions).filter { o in
                guard let k = fileKinds[o.kind] else { return true }
                return !baseSessions.contains { $0.kind == k && $0.cwd == o.cwd }
            }
            let sessions = off.contains("sessions") ? [] :
                (baseSessions + otherSessions).sorted { $0.lastActivity > $1.lastActivity }
            s.agents = AgentsSample(
                topCPU: Array(procs.sorted { $0.cpu > $1.cpu }.prefix(12)),
                topMemory: Array(procs.sorted { $0.rssKB > $1.rssKB }.prefix(12)),
                agents: agents,
                sessions: sessions)
        }
        if r.usage { s.usage = usageTracker.update() }
        if r.energy { s.energy = energyReader.read(limit: 40) }   // todas as que contam, para somar desde a última carga
        return s
    }
}
