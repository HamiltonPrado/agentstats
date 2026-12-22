import AppKit
import SwiftUI

/// `--snapshot <pasta>`: cada separador em PNG (claro e escuro), sempre com os dados do `DemoData`.
@MainActor
enum Snapshot {
    /// Fora do ecrã, mas a dizer-se ativa: senão os interruptores e os seletores saem apagados.
    private final class Window: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    /// As preferências de quem corre as capturas (largura, densidade, ordem…) nunca aparecem nelas: os valores de
    /// origem tapam as gravadas, só neste processo. O que vier na linha de comandos continua a mandar.
    private static func useNeutralPreferences() {
        var neutral: [String: Any] = [
            PanelWidth.defaultsKey: PanelWidth.normal.rawValue, TextSize.defaultsKey: TextSize.normal.rawValue,
            PrefKey.accentHex: PrefKey.defaultAccentHex, PrefKey.showLimits: true,
            PrefKey.toolsSection: ToolSection.windows.rawValue,
            "appearance.theme": PanelTheme.system.rawValue, "panel.density": PanelDensity.normal.rawValue,
            "panel.showUsage": true, "panel.showActivity": true,
            "agents.showRecent": false, "agents.showRecentSection": true, "agents.showHistorySection": true,
            TabLayout.orderKey: "", TabLayout.hiddenKey: "", TabLayout.startKey: TabLayout.lastUsed, TabLayout.shortcutsKey: false,
            "usage.expanded": false, "proc.sortByMem": false, "system.detail": "cpu",
            "capture.copy": true, "capture.microphone": false, "capture.clicks": false, "capture.qrOpen": false,
            "screen.colorFormat": "hex", "cleaning.minutes": 2, "files.onlyOld": false,
            "profiles.active": "custom", "windows.shortcuts": true, "budget.enabled": false,
            "hotkey": GlobalHotKey.defaultPreset, MicMute.hotkeyKey: MicMute.defaultPreset,
            MenuBarStyle.defaultsKey: MenuBarStyle.labeled.rawValue, MenuBarDrawer.colorDotKey: false,
            MenuBarDrawer.metricOrderKey: MenuBarMetric.defaultOrder,
        ]
        for metric in MenuBarMetric.allCases { neutral[metric.key] = metric.defaultOn }
        let given = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        UserDefaults.standard.setVolatileDomain(neutral.merging(given) { _, cli in cli }, forName: UserDefaults.argumentDomain)
    }

    static func write(to dir: String) {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let folder = URL(fileURLWithPath: dir)
        useNeutralPreferences()
        let m = DemoData.load()
        if ProcessInfo.processInfo.environment["AGENTSTATS_FAKE_ALERT"] != nil {
            m.activeAlerts = [
                SystemAlert(kind: .cpu, value: "92%", since: Date().addingTimeInterval(-45), detail: "node (74%)"),
                SystemAlert(kind: .temp, value: "91 °C", since: Date().addingTimeInterval(-30), detail: "node (74%)"),
            ]
        }
        UpdateStore.shared.loadDemo(ProcessInfo.processInfo.environment["AGENTSTATS_FAKE_UPDATE"] != nil
            ? Release(version: "1.19", page: URL(string: "https://github.com/HamiltonPrado/agentstats/releases")!) : nil)
        var failed = false
        for scheme in [ColorScheme.light, .dark] {
            let dark = scheme == .dark
            // As Definições são uma janela própria, com barra lateral: captura-se a janela.
            let fake = ProcessInfo.processInfo.environment["AGENTSTATS_FAKE_APPROVAL"] != nil
            for section in [fake ? SettingsSection.claudeCode : .general] {
                let view = SettingsWindowContent(section: section)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(m)
                    .environment(\.colorScheme, scheme)
                    .environment(\.controlActiveState, .key)
                let file = folder.appendingPathComponent("settings-\(dark ? "dark" : "light").png")
                if !render(AnyView(view), dark: dark, scale: 2, to: file) { failed = true }
            }
            for tab in Tab.allCases where tab != .settings {
                let view = PanelView(forcedTab: tab, scrollable: false)
                    .fixedSize(horizontal: false, vertical: true)
                    .environment(m)
                    .environment(\.colorScheme, scheme)
                    .environment(\.controlActiveState, .key)
                    .background(Color.panel)   // os cantos, que no popover são recortados
                let file = folder.appendingPathComponent("\(tab.rawValue)-\(dark ? "dark" : "light").png")
                if !render(AnyView(view), dark: dark, scale: 2, to: file) { failed = true }
            }
        }
        for scheme in [ColorScheme.light, .dark] {
            let view = PanelView(forcedTab: .agents, forcedPalette: true, scrollable: false)
                .fixedSize(horizontal: false, vertical: true)
                .environment(m).environment(\.colorScheme, scheme).environment(\.controlActiveState, .key)
                .background(Color.panel)
            let file = folder.appendingPathComponent("palette-\(scheme == .dark ? "dark" : "light").png")
            if !render(AnyView(view), dark: scheme == .dark, scale: 2, to: file) { failed = true }
        }
        let bar = MenuBarLabel().environment(m).padding(4).background(Color.white)
        if !render(AnyView(bar), dark: false, scale: 3, to: folder.appendingPathComponent("menubar.png")) { failed = true }
        if failed {
            print("não consegui gravar todas as capturas em \(dir)")
            exit(1)
        }
    }

    /// Com uma janela a sério, e não com o ImageRenderer, que desenha os controlos do AppKit como blocos amarelos.
    /// Só desenha a própria vista: não capta o ecrã.
    private static func render(_ view: AnyView, dark: Bool, scale: CGFloat, to file: URL) -> Bool {
        let host = NSHostingView(rootView: view)
        let window = Window(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                            styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        // As animações e os onAppear podem mudar a altura.
        let size = host.fittingSize
        window.setContentSize(size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        defer { window.close() }

        guard size.width > 0, size.height > 0,
              let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale),
                                         pixelsHigh: Int(size.height * scale), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return false }
        rep.size = size
        host.cacheDisplay(in: NSRect(origin: .zero, size: size), to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        do { try png.write(to: file) } catch { return false }
        return true
    }
}
