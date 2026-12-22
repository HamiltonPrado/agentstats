import Foundation

/// Os números que a barra de menus mostra.
struct BarReadings: Equatable, Sendable {
    var cpu = 0.0
    var ram = 0.0
    var gpu: Double?
    var temp: Double?
    var up = 0.0
    var down = 0.0
}

/// Junta as amostras até à próxima atualização da barra: mostra-se a média de todo esse tempo,
/// e não só a última amostra (uma pausa ou um pico de 2 s passava por ser o valor dos 4).
struct BarAverage {
    private var seconds = 0.0
    private var cpu = 0.0, up = 0.0, down = 0.0
    private var gpu = 0.0, gpuSeconds = 0.0
    private var started = false

    /// De quanto em quanto tempo a barra muda. Com o painel aberto, a cada amostra: os dois mostram o mesmo.
    static func window(refresh: Double, panelOpen: Bool) -> Double {
        panelOpen ? 0 : refresh >= 4 ? refresh : refresh * 2
    }

    /// `interval`: os segundos que a amostra mede. Zero quando não há medição nova. Devolve os valores
    /// quando já passou a janela (a primeira medição sai logo, para a barra não arrancar a 0%).
    mutating func add(_ r: BarReadings, interval: Double, window: Double) -> BarReadings? {
        guard interval > 0 else { return nil }
        seconds += interval
        cpu += r.cpu * interval
        up += r.up * interval
        down += r.down * interval
        if let g = r.gpu { gpu += g * interval; gpuSeconds += interval }
        // 5% de folga: os temporizadores não são certos ao milissegundo.
        guard !started || seconds >= window * 0.95 else { return nil }
        // A memória e a temperatura são o valor de agora: não são taxas.
        let out = BarReadings(cpu: cpu / seconds, ram: r.ram, gpu: gpuSeconds > 0 ? gpu / gpuSeconds : nil,
                              temp: r.temp, up: up / seconds, down: down / seconds)
        self = BarAverage()
        started = true
        return out
    }
}
