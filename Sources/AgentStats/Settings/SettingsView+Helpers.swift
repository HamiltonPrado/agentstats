import SwiftUI

// As peças comuns das Definições (grupos, linhas, limites) e a lógica dos perfis e da ordem das métricas.
// No ficheiro principal ficam só as secções.
extension SettingsView {
    /// Com a Scriptable no iCloud, o script aparece sozinho; sem ela, abre-se na app Ficheiros.
    var widgetHowTo: String {
        FileManager.default.fileExists(atPath: WidgetExport.scriptableFolder.path)
            ? L("No iPhone: abre a Scriptable, o script \"AgentStats\" já lá está. Junta um widget Scriptable e escolhe-o.")
            : L("No iPhone: instala a Scriptable e volta a ligar esta opção. Ou abre iCloud Drive → AgentStats na app Ficheiros e partilha o AgentStats.js para a Scriptable.")
    }

    var metricSettings: [MenuBarMetricSetting] {
        [
            .init(id: "agents", icon: "terminal", title: "Agentes", subtitle: "A trabalhar e total", isEnabled: $showAgents),
            .init(id: "cpu", icon: "cpu", title: "CPU", isEnabled: $showCPU),
            .init(id: "ram", icon: "memorychip", title: "Memória", isEnabled: $showRAM),
            .init(id: "temp", icon: "thermometer.medium", title: "Temperatura", subtitle: "Máximo da CPU", isEnabled: $showTemp),
            .init(id: "gpu", icon: "cube", title: "GPU", isEnabled: $showGPU),
            .init(id: "net", icon: "network", title: "Rede", subtitle: "Upload e download", isEnabled: $showNet),
            .init(id: "battery", icon: "battery.75percent", title: "Bateria", isEnabled: $showBattery),
            .init(id: "limits", icon: "gauge.with.needle", title: "Limites do plano", subtitle: "O mais gasto do Claude e do Codex", isEnabled: $showBarLimits),
        ]
    }

    var orderedMetrics: [MenuBarMetricSetting] {
        let byID = Dictionary(uniqueKeysWithValues: metricSettings.map { ($0.id, $0) })
        let defaults = metricSettings.map(\.id)
        var seen = Set<String>()
        var ids = barOrder.split(separator: ",").map(String.init)
            .filter { byID[$0] != nil && seen.insert($0).inserted }
        ids += defaults.filter { seen.insert($0).inserted }
        return ids.compactMap { byID[$0] }
    }

    var accentColorBinding: Binding<Color> {
        Binding(get: { Color(hexRGB: accentHex) }, set: { accentHex = $0.hexRGB })
    }

    var currentSnapshot: SettingsSnapshot {
        SettingsSnapshot(
            barOrder: barOrder,
            showAgents: showAgents, showCPU: showCPU, showRAM: showRAM, showTemp: showTemp,
            showGPU: showGPU, showNet: showNet, showBattery: showBattery,
            showUsage: showUsage, showActivity: showActivity,
            showRecentSection: showRecentSection, showHistorySection: showHistorySection,
            density: densityRawValue, theme: appearanceThemeRaw, accentHex: accentHex, showLimits: showLimits,
            showBarLimits: showBarLimits
        )
    }

    func selectProfile(_ profile: String) {
        savedProfile.value = nil
        activeProfile = profile
        guard profile != "custom" else { return }

        let saved = profile == "work" ? workProfileData : monitoringProfileData
        if let data = saved.data(using: .utf8), let snapshot = try? JSONDecoder().decode(SettingsSnapshot.self, from: data) {
            apply(snapshot)
        } else {
            apply(profile == "work" ? .workDefault : .monitoringDefault)
        }
    }

    func saveActiveProfile() {
        guard activeProfile != "custom",
              let data = try? JSONEncoder().encode(currentSnapshot),
              let json = String(data: data, encoding: .utf8) else { return }
        if activeProfile == "work" { workProfileData = json }
        else { monitoringProfileData = json }
        savedProfile.value = activeProfile
    }

    func apply(_ snapshot: SettingsSnapshot) {
        barOrder = snapshot.barOrder
        showAgents = snapshot.showAgents; showCPU = snapshot.showCPU; showRAM = snapshot.showRAM
        showTemp = snapshot.showTemp; showGPU = snapshot.showGPU; showNet = snapshot.showNet
        showBattery = snapshot.showBattery
        if let limits = snapshot.showBarLimits { showBarLimits = limits }
        showUsage = snapshot.showUsage; showActivity = snapshot.showActivity
        showRecentSection = snapshot.showRecentSection; showHistorySection = snapshot.showHistorySection
        densityRawValue = snapshot.density
        appearanceThemeRaw = snapshot.theme
        accentHex = snapshot.accentHex
        if let limits = snapshot.showLimits { showLimits = limits }
    }

    func moveMetric(_ dragged: String?, to target: String) -> Bool {
        var ids = orderedMetrics.map(\.id)
        guard let dragged, dragged != target, let from = ids.firstIndex(of: dragged), let to = ids.firstIndex(of: target) else { return false }
        ids.remove(at: from)
        ids.insert(dragged, at: to)
        barOrder = ids.joined(separator: ",")
        return true
    }

    func moveMetric(from index: Int, by offset: Int) {
        var ids = orderedMetrics.map(\.id)
        let destination = index + offset
        guard ids.indices.contains(index), ids.indices.contains(destination) else { return }
        ids.swapAt(index, destination)
        barOrder = ids.joined(separator: ",")
    }

    /// Limite de um alerta: o nome, o slider e o valor numa linha, por baixo do interruptor.
    func limit(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>, step: Double,
               format: @escaping (Double) -> String) -> some View {
        HStack(spacing: DS.md) {
            Text(L(title)).font(DS.meta).foregroundStyle(Color.text2).frame(width: 150, alignment: .leading)
            // Sem "step" no Slider: o macOS desenhava uma marca por passo. Arredonda-se aqui.
            Slider(value: Binding(get: { value.wrappedValue },
                                  set: { value.wrappedValue = min(max(($0 / step).rounded() * step, range.lowerBound), range.upperBound) }),
                   in: range)
                .controlSize(.small).labelsHidden()
                .accessibilityLabel(L(title))
                .accessibilityValue(L(format(value.wrappedValue)))
            Text(L(format(value.wrappedValue)))
                .font(DS.body.monospacedDigit()).foregroundStyle(Color.primary)
                .lineLimit(1).fixedSize()
                .frame(minWidth: 64, alignment: .trailing)
        }
    }

    /// Uma linha que se pode reordenar e ligar: ícone, nome, setas e interruptor (métricas da barra e separadores).
    func orderRow(icon: String, title: String, subtitle: String?, isOn: Binding<Bool>, first: Bool, last: Bool,
                  locked: Bool = false, move: @escaping (Int) -> Void) -> some View {
        HStack(spacing: DS.md) {
            Image(systemName: "line.3.horizontal").font(DS.meta).foregroundStyle(Color.text3).accessibilityHidden(true)
            Image(systemName: icon).font(DS.body).foregroundStyle(Color.text2).frame(width: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L(title)).font(.system(size: 13)).foregroundStyle(isOn.wrappedValue ? Color.primary : Color.text3)
                if let subtitle { Text(L(subtitle)).font(DS.meta).foregroundStyle(Color.text3) }
            }
            Spacer(minLength: DS.sm)
            HStack(spacing: 2) {
                Button { move(-1) } label: { Image(systemName: "chevron.up").frame(width: 18, height: 18) }
                    .disabled(first)
                    .help(String(localized: "Mover \(L(title)) para cima"))
                    .accessibilityLabel(String(localized: "Mover \(L(title)) para cima"))
                Button { move(1) } label: { Image(systemName: "chevron.down").frame(width: 18, height: 18) }
                    .disabled(last)
                    .help(String(localized: "Mover \(L(title)) para baixo"))
                    .accessibilityLabel(String(localized: "Mover \(L(title)) para baixo"))
            }
            .buttonStyle(.borderless).font(DS.meta).foregroundStyle(Color.text2)
            Toggle(L(title), isOn: isOn).toggleStyle(.switch).controlSize(.small).labelsHidden()
                .disabled(locked)   // fica sempre pelo menos um
        }
        .padding(.horizontal, DS.md).padding(.vertical, subtitle == nil ? 8 : 7)
        .contentShape(Rectangle())
    }
}
