import SwiftUI
import AppKit

struct ProcessesView: View {
    @Environment(Monitor.self) private var m
    @AppStorage("proc.sortByMem") private var sortByMem = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let list = Array((sortByMem ? m.topMemory : m.topProcesses).prefix(10))
        let maxValue = max(sortByMem ? Double(list.first?.rssKB ?? 1) : (list.first?.cpu ?? 1), 1)

        VStack(alignment: .leading, spacing: DS.md) {
            PillPicker(options: [("CPU", false), ("Memória", true)], selection: $sortByMem)

            VStack(spacing: 0) {
                // Sem linhas entre as filas: a barra de cada uma já as separa.
                ForEach(list) { p in ProcRow(p: p, sortByMem: sortByMem, maxValue: maxValue) }
            }
            .cardStyle(padding: DS.xs)
        }
    }
}

struct ProcRow: View {
    @Environment(Monitor.self) private var m
    let p: ProcSample
    let sortByMem: Bool
    let maxValue: Double
    @StateObject private var hover = Box(false)

    var body: some View {
        let running = AppInfo.lookup(p.pid)
        let fraction = sortByMem ? Double(p.rssKB) / maxValue : p.cpu / maxValue
        let name = running.name ?? p.name
        let cpu = Fmt.num(p.cpu, 1) + "%", mem = Fmt.bytesShort(p.rssKB * 1024)
        HStack(alignment: .center, spacing: DS.sm + 2) {
            Group {
                if let icon = running.icon {
                    Image(nsImage: icon).resizable()
                } else {
                    // Sem app: uma peça do macOS (WindowServer…) ou um comando (claude, node, python…).
                    Image(systemName: ProcessReader.isSystem(p) ? "gearshape" : "terminal")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.text2)
                        .frame(width: 20, height: 20)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(DS.raised))
                }
            }
            .frame(width: 20, height: 20)

            // O nome tem a largura toda; os valores ficam à direita, o que ordena em cima e mais forte.
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: DS.sm) {
                    Text(L(name)).font(DS.body).lineLimit(1).truncationMode(.middle)
                    Spacer(minLength: 0)
                    Text(L(sortByMem ? mem : cpu))
                        .font(DS.body.monospacedDigit().weight(.medium))
                        .foregroundStyle(!sortByMem && p.cpu > 80 ? Color.attentionText : Color.primary)
                        .fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: DS.sm) {
                    Text("PID \(String(p.pid)) · \(Fmt.etime(p.elapsed))")
                        .font(DS.meta.monospacedDigit()).foregroundStyle(Color.text3).lineLimit(1)
                    Spacer(minLength: 0)
                    Text(L(sortByMem ? cpu : mem)).font(DS.meta.monospacedDigit()).foregroundStyle(Color.text3).fixedSize()
                }
                Bar(value: fraction, color: .appAccent, height: 3)
            }
        }
        // As ações ao passar o rato, por cima dos valores: não guardam espaço quando não se veem.
        .overlay(alignment: .trailing) {
            if hover.value {
                Menu { actions(running) } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .foregroundStyle(Color.text2)
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(Capsule().fill(DS.card).shadow(color: DS.cardShadow, radius: 3, y: 1))
                    .offset(y: -9)
                    .help("Ações")
                    .accessibilityLabel(L("Ações"))
            }
        }
        .padding(.horizontal, DS.sm).padding(.vertical, DS.sm)
        .background(RoundedRectangle(cornerRadius: DS.rControl).fill(hover.value ? DS.surface : .clear))
        .onHover { hover.value = $0 }
        .contextMenu { actions(running) }
    }

    @ViewBuilder private func actions(_ running: AppInfo.Entry) -> some View {
        Button("Terminar \(running.name ?? p.name)…") { ProcessKiller.confirmAndTerminate(pid: p.pid, name: running.name ?? p.name) }
        Button("Forçar saída…", role: .destructive) { ProcessKiller.confirmAndTerminate(pid: p.pid, name: running.name ?? p.name, force: true) }
        Divider()
        Button("Copiar PID (\(String(p.pid)))") { ClipboardStore.shared.copy("\(p.pid)") }
    }
}
