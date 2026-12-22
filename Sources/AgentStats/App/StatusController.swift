import SwiftUI
import AppKit
import ServiceManagement
import Combine
import UserNotifications

@MainActor
final class StatusController: NSObject, NSPopoverDelegate {
    private let monitor: Monitor
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    /// O painel só existe enquanto está aberto: fechado, o SwiftUI não o recalcula a cada amostra.
    private let host = NSHostingController(rootView: AnyView(EmptyView()))
    private var lastIconSignature = ""
    private var cancellables = Set<AnyCancellable>()
    private let hotKey = GlobalHotKey()
    private let tabKeys = TabHotKeys()
    /// Cliques noutras apps ou na secretária: fecham o painel, como nos menus do macOS.
    private var outsideClicks: Any?

    init(monitor: Monitor) {
        self.monitor = monitor
        super.init()

        // A altura acompanha o conteúdo (até ao máximo do PanelView), em passos de 8 pt.
        host.sizingOptions = [.preferredContentSize]
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.delegate = self

        if let button = item.button {
            button.target = self
            button.action = #selector(clicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.imagePosition = .imageOnly
        }
        updateIcon()

        // Atualiza o ícone quando há novas amostras ou quando as definições mudam
        monitor.onUpdate = { [weak self] in self?.updateIcon() }
        ApprovalStore.shared.onChange = { [weak monitor] in monitor?.approvalsChanged() }
        CaptureStore.shared.onChange = { [weak self] in self?.updateIcon() }
        TimerStore.shared.onChange = { [weak self] in self?.updateIcon() }
        MicMuteStore.shared.onChange = { [weak self] in self?.updateIcon() }
        MeetingsStore.shared.onChange = { [weak self] in self?.updateIcon() }
        PresentationMode.shared.onChange = { [weak self] in self?.updateIcon() }
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(60), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateIcon()
                self?.hotKey.register(GlobalHotKey.configured)   // só re-regista se a escolha mudou
                self?.updateTabKeys()
                MicMuteStore.shared.registerHotKey()
                WindowShortcuts.update()
                ShortcutsOverlay.shared.updateHotKey()
            }
            .store(in: &cancellables)

        // Atalho global para abrir e fechar o painel
        GlobalHotKey.handler = { [weak self] in self?.toggle(nil) }
        hotKey.register(GlobalHotKey.configured)
        TabHotKeys.install { [weak self] number in
            if let tab = TabLayout.shortcutTab(number, visible: TabLayout.currentVisible) { self?.show(tab) }
        }
        updateTabKeys()
    }

    private func updateTabKeys() {
        let on = UserDefaults.standard.bool(forKey: TabLayout.shortcutsKey)
        tabKeys.update(count: on ? TabLayout.currentVisible.count : 0)
    }

    private static let tabKey = "panel.tab2"

    /// Atalho de um separador: abre o painel nele; se já estava aberto nele, fecha.
    func show(_ tab: Tab) {
        if CaptureStore.shared.isRecording {
            CaptureStore.shared.stop()
            return
        }
        let current = UserDefaults.standard.string(forKey: Self.tabKey)
        if popover.isShown {
            if current == tab.rawValue { popover.performClose(nil) } else { UserDefaults.standard.set(tab.rawValue, forKey: Self.tabKey) }
            return
        }
        UserDefaults.standard.set(tab.rawValue, forKey: Self.tabKey)
        present()
    }

    /// O que o VoiceOver diz sobre o ícone da barra de menus.
    private func spokenSummary() -> String {
        let m = monitor
        if let recording = CaptureStore.shared.menuBarText { return String(localized: "AgentStats, a gravar o ecrã, \(recording). Clicar para parar") }
        var parts = ["AgentStats"]
        let waiting = m.needsAttentionCount
        if waiting == 1 { parts.append(String(localized: "\(waiting) agente precisa de ti")) }
        if waiting > 1 { parts.append(String(localized: "\(waiting) agentes precisam de ti")) }
        parts.append(String(localized: "\(m.workingCount) de \(m.liveAgentCount) agentes a trabalhar"))
        if !m.activeAlerts.isEmpty { parts.append(m.activeAlerts.map(\.kind.label).joined(separator: " e ")) }
        parts.append(String(localized: "CPU \(Fmt.pct(m.bar.cpu))"))
        parts.append(String(localized: "memória \(Fmt.pct(m.bar.ram))"))
        if let t = m.bar.temp { parts.append(String(localized: "temperatura \(Fmt.num(t, 0)) graus")) }
        return parts.joined(separator: ", ")
    }

    /// Texto que a barra de menus mostraria: só se volta a desenhar o ícone quando muda.
    private func iconSignature() -> String {
        let d = UserDefaults.standard
        let m = monitor
        // Os números vêm de `m.bar`, que já só muda de 4 em 4 s: qualquer mudança aqui redesenha logo.
        // Construída passo a passo, com tipos explícitos: um único array literal com tantas expressões
        // condicionais fazia o compilador do Xcode 16 desistir da verificação de tipos.
        var parts: [String] = []
        if let recording = CaptureStore.shared.menuBarText { return "gravar:" + recording }
        parts.append((m.activeAlerts.isEmpty ? "" : "!") + (TimerStore.shared.menuBarText ?? "") + (MicMuteStore.shared.muted ? "mic" : "") + (MeetingsStore.shared.menuBarText ?? "") + (PresentationMode.shared.active ? "apr" : ""))
        parts.append(String(m.needsAttentionCount))
        parts.append(MenuBarMetric.agents.isOn ? "\(m.workingCount)/\(m.liveAgentCount)" : "")
        // configuração e aparência da barra: mudar qualquer uma redesenha o ícone
        parts.append(d.string(forKey: MenuBarDrawer.metricOrderKey) ?? "")
        parts.append(MenuBarStyle.current.rawValue)
        parts.append(Pref.bool(MenuBarDrawer.colorDotKey, false) ? "cor" : "")
        parts.append(item.button?.effectiveAppearance.name.rawValue ?? "")
        if MenuBarStyle.current == .graphs { parts.append("\(m.bar)") }
        if MenuBarMetric.cpu.isOn { parts.append(Fmt.pct(m.bar.cpu)) }
        if MenuBarMetric.ram.isOn { parts.append(Fmt.pct(m.bar.ram)) }
        if MenuBarMetric.gpu.isOn, let g = m.bar.gpu { parts.append(Fmt.pct(g)) }
        if MenuBarMetric.temp.isOn, let t = m.bar.temp { parts.append(String(format: "%.0f", t)) }
        if MenuBarMetric.net.isOn {
            let up: String = Fmt.rate(m.bar.up, short: true)
            let down: String = Fmt.rate(m.bar.down, short: true)
            parts.append(up + down)
        }
        if MenuBarMetric.battery.isOn, let b = m.battery { parts.append(Fmt.pct(b.percent) + (b.isCharging ? "c" : "")) }
        if MenuBarMetric.limits.isOn {
            for l in m.planLimits { if let w = l.tightest { parts.append(w.id + Fmt.pct(w.usedPercent / 100)) } }
        }
        return parts.joined(separator: "|")
    }

    private func updateIcon() {
        if Monitor.disabled.contains("icon") { return }
        let sig = iconSignature()
        item.button?.setAccessibilityLabel(spokenSummary())
        guard sig != lastIconSignature else { return }
        lastIconSignature = sig
        item.button?.image = MenuBarDrawer.image(monitor, appearance: item.button?.effectiveAppearance,
                                                recording: CaptureStore.shared.menuBarText, timer: TimerStore.shared.menuBarText,
                                                micMuted: MicMuteStore.shared.muted, meeting: MeetingsStore.shared.menuBarText,
                                                presenting: PresentationMode.shared.active)
    }

    func saveHistory() { monitor.saveHistory() }

    func focusSession(id: String) {
        popover.performClose(nil)
        monitor.focus(sessionID: id)
    }

    /// Com um pedido por responder nessa sessão, abre o painel com ele no topo. Senão, vai para o agente.
    func openFromNotification(session id: String) {
        let store = ApprovalStore.shared
        guard store.requests.contains(where: { $0.transcript == id }) else { return focusSession(id: id) }
        store.spotlight = id
        UserDefaults.standard.set(Tab.agents.rawValue, forKey: Self.tabKey)
        if popover.isShown {
            // Refaz-se: sai do ⌘K e volta ao topo.
            host.rootView = AnyView(PanelView().id(UUID()).environment(monitor))
        } else {
            present()
        }
    }

    /// Fecha o painel e traz para a frente a app do agente.
    func open(_ session: AgentSession) {
        popover.performClose(nil)
        if !monitor.focus(session), let cwd = session.cwd {
            NSWorkspace.shared.open(URL(fileURLWithPath: cwd))   // sem app encontrada: abre a pasta
        }
    }

    func closePanel() { popover.performClose(nil) }

    func togglePanel() { toggle(nil) }

    /// Abre o painel neste separador (ou muda para ele, se já estiver aberto). Nunca fecha.
    func reveal(_ tab: Tab) {
        UserDefaults.standard.set(tab.rawValue, forKey: Self.tabKey)
        if !popover.isShown { present() }
    }

    var monitorForCommands: Monitor { monitor }

    private var settingsWindow: NSWindow?

    /// As Definições numa janela, como nas apps do macOS (⌘, ou a roda dentada).
    func openSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            // Separadores na barra, como as definições do Safari: a janela muda de altura com cada um.
            let tabs = SettingsTabsController(monitor: monitor)
            let w = NSWindow(contentViewController: tabs)
            w.styleMask = [.titled, .closable, .miniaturizable]
            w.toolbarStyle = .preference
            w.isReleasedWhenClosed = false
            w.center()   // a altura vem de cada separador; não se guarda o tamanho
            settingsWindow = w
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func openPanel() {
        popover.behavior = .applicationDefined   // diagnóstico: fica aberto mesmo ao clicar noutro sítio
        if !popover.isShown { toggle(nil) }
    }

    /// Botão direito (ou Control+clique, ou clique secundário no trackpad): o menu da app, como nos outros ícones.
    @objc private func clicked(_ sender: Any?) {
        if let e = NSApp.currentEvent, e.type == .rightMouseUp || e.modifierFlags.contains(.control) {
            showMenu()
        } else {
            toggle(sender)
        }
    }

    private func showMenu() {
        guard let button = item.button else { return }
        if popover.isShown { popover.performClose(nil) }
        let menu = NSMenu()
        func add(_ title: String, _ key: String = "", _ action: @escaping () -> Void) {
            let i = NSMenuItem(title: L(title), action: #selector(MenuAction.run), keyEquivalent: key)
            let target = MenuAction(action)
            i.target = target
            i.representedObject = target   // o NSMenuItem não guarda o target: fica vivo assim
            menu.addItem(i)
        }
        add("Abrir AgentStats") { [weak self] in self?.toggle(nil) }
        menu.addItem(.separator())
        for tab in TabLayout.currentVisible where tab != .settings {
            add(tab.title) { [weak self] in self?.show(tab) }
        }
        menu.addItem(.separator())
        let quick = QuickTogglesStore.shared
        add(PresentationMode.shared.active ? "Sair do modo apresentação" : "Modo apresentação") { Task { await PresentationMode.shared.toggle() } }
        add(QuickToggles.isDark ? "Modo claro" : "Modo escuro") { Task { await quick.toggleDarkMode() } }
        add(QuickToggles.desktopIconsShown ? "Esconder ícones da secretária" : "Mostrar ícones da secretária") {
            Task { await quick.toggleDesktopIcons() }
        }
        let mic = MicMuteStore.shared
        add(mic.muted ? "Ligar o microfone" : "Silenciar o microfone") { mic.toggle() }
        menu.addItem(.separator())
        add("Definições…", ",") { [weak self] in self?.openSettings() }
        add("Abrir Monitor de Atividade") {
            NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
        }
        menu.addItem(.separator())
        add("Sair do AgentStats", "q") { NSApp.terminate(nil) }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.height + 5), in: button)
    }

    @objc private func toggle(_ sender: Any?) {
        // A gravar, clicar no ícone (ou o atalho) para logo, sem abrir o painel para dentro do vídeo.
        if CaptureStore.shared.isRecording {
            CaptureStore.shared.stop()
            return
        }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            let d = UserDefaults.standard
            let stored = Tab(rawValue: d.string(forKey: Self.tabKey) ?? "") ?? .agents
            var tab = TabLayout.tabOnOpen(stored: stored, start: d.string(forKey: TabLayout.startKey), visible: TabLayout.currentVisible)
            // As Definições têm janela própria: o painel abre sempre num separador.
            if tab == .settings { tab = TabLayout.currentVisible[0] }
            if tab != stored { d.set(tab.rawValue, forKey: Self.tabKey) }
            present()
        }
    }

    private func present() {
        guard let button = item.button else { return }
        QuickPaste.rememberFrontApp()
        host.rootView = AnyView(PanelView().environment(monitor))
        monitor.panelOpen = true
        monitor.sample()   // dados frescos ao abrir
        NSApp.activate()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
        // O .transient às vezes deixa-o aberto (clique na secretária, noutro ecrã): isto garante que fecha.
        if outsideClicks == nil, popover.behavior == .transient {
            outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] _ in
                MainActor.assumeIsolated { self?.popover.performClose(nil) }
            }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
        outsideClicks = nil
        host.rootView = AnyView(EmptyView())
        monitor.panelOpen = false
        ApprovalStore.shared.spotlight = nil
    }
}

/// Liga um item de menu a um bloco.
private final class MenuAction: NSObject {
    let action: () -> Void
    init(_ action: @escaping () -> Void) { self.action = action }
    @objc func run() { action() }
}
