import SwiftUI

// Os tipos das Definições que não são vista: as métricas, os perfis guardados e as secções.

struct MenuBarMetricSetting: Identifiable {
    let id: String
    let icon: String
    let title: String
    var subtitle: String? = nil
    let isEnabled: Binding<Bool>
}

struct SettingsSnapshot: Codable, Equatable {
    let barOrder: String
    let showAgents: Bool
    let showCPU: Bool
    let showRAM: Bool
    let showTemp: Bool
    let showGPU: Bool
    let showNet: Bool
    let showBattery: Bool
    let showUsage: Bool
    let showActivity: Bool
    let showRecentSection: Bool
    let showHistorySection: Bool
    let density: String
    let theme: String
    let accentHex: String
    /// Opcional: os perfis gravados antes de existir continuam a ler-se (nil = não mexe).
    var showLimits: Bool? = nil
    /// Os limites na barra de menus (também opcional, pela mesma razão).
    var showBarLimits: Bool? = nil

    static let workDefault = SettingsSnapshot(
        barOrder: "agents,cpu,ram,temp,net,gpu,battery",
        showAgents: true, showCPU: true, showRAM: true, showTemp: true,
        showGPU: false, showNet: true, showBattery: false,
        showUsage: true, showActivity: false, showRecentSection: true, showHistorySection: false,
        density: PanelDensity.compact.rawValue, theme: PanelTheme.system.rawValue, accentHex: PrefKey.defaultAccentHex
    )

    static let monitoringDefault = SettingsSnapshot(
        barOrder: MenuBarMetric.defaultOrder,
        showAgents: true, showCPU: true, showRAM: true, showTemp: true,
        showGPU: true, showNet: true, showBattery: true,
        showUsage: true, showActivity: true, showRecentSection: true, showHistorySection: true,
        density: PanelDensity.detailed.rawValue, theme: PanelTheme.dark.rawValue, accentHex: PrefKey.defaultAccentHex
    )
}

/// Secções das Definições: os separadores na barra da janela, como nas definições do Safari ou do Mail.
enum SettingsSection: String, CaseIterable, Identifiable {
    case general, menuBar, panel, alerts, claudeCode, energy, iphone, rules
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "Geral"
        case .menuBar: "Barra de menus"
        case .panel: "Painel"
        case .alerts: "Alertas"
        case .claudeCode: "Claude Code"
        case .energy: "Energia"
        case .iphone: "iPhone"
        case .rules: "Regras"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .menuBar: "menubar.rectangle"
        case .panel: "rectangle.split.3x1"
        case .alerts: "bell.badge"
        case .claudeCode: "terminal"
        case .energy: "bolt"
        case .iphone: "iphone"
        case .rules: "wand.and.stars"
        }
    }

    /// A largura do conteúdo das Definições.
    static let contentWidth: CGFloat = 600
    /// Uma altura só para todos os separadores (cabe num MacBook Air, com a barra da janela e a do menu).
    @MainActor static var contentHeight: CGFloat {
        min(640, max(360, (NSScreen.main?.visibleFrame.height ?? 800) - 150))
    }

    /// As secções antigas (Aspeto, Perfis, Sobre…) abrem no sítio para onde passaram.
    static func stored(_ raw: String) -> SettingsSection {
        switch raw {
        case "appearance": .panel
        case "profiles", "about": .general
        default: SettingsSection(rawValue: raw) ?? .general
        }
    }
}
