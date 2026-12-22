import Foundation
import Darwin
import IOKit

enum GPUReader {
    /// A ocupação neste instante. O macOS não dá um contador acumulado, por isso uma leitura só diz pouco:
    /// com a GPU a 40%, uma leitura calha em 0% ou em 98%. Para um valor certo usa-se o `GPUSampler`.
    static func read() -> Double? {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iter) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iter) }
        var best: Double?
        var svc = IOIteratorNext(iter)
        while svc != 0 {
            if let perf = IORegistryEntryCreateCFProperty(svc, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0)?
                .takeRetainedValue() as? [String: Any],
               let u = (perf["Device Utilization %"] as? NSNumber)?.doubleValue {
                best = max(best ?? 0, u / 100)
            }
            IOObjectRelease(svc)
            svc = IOIteratorNext(iter)
        }
        return best
    }
}

/// Lê a GPU 4 vezes por segundo e dá a média. Cada leitura custa cerca de 0,02 ms; mesmo assim
/// só corre enquanto a GPU está à vista (na barra de menus ou com o painel aberto).
final class GPUSampler: @unchecked Sendable {
    private let queue = DispatchQueue(label: "local.agentstats.gpu", qos: .utility)
    private let reader: @Sendable () -> Double?
    private var timer: DispatchSourceTimer?
    private var sum = 0.0
    private var count = 0

    init(reader: @escaping @Sendable () -> Double? = GPUReader.read) { self.reader = reader }

    deinit { timer?.cancel() }

    /// A média desde a última chamada. `continuous` liga ou desliga as leituras pelo meio.
    func average(continuous: Bool) -> Double? {
        queue.sync {
            if continuous, timer == nil {
                let t = DispatchSource.makeTimerSource(queue: queue)
                t.schedule(deadline: .now() + 0.25, repeating: 0.25, leeway: .milliseconds(50))
                t.setEventHandler { [weak self] in self?.collect() }
                timer = t
                t.resume()
            } else if !continuous, let t = timer {
                t.cancel()
                timer = nil
            }
            collect()
            defer { sum = 0; count = 0 }
            return count > 0 ? sum / Double(count) : nil
        }
    }

    private func collect() {
        guard let v = reader() else { return }
        sum += v
        count += 1
    }
}
