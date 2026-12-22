import SwiftUI
import ServiceManagement

/// As Definições como as do macOS: barra lateral com as secções e um formulário agrupado nativo de cada lado.
struct SettingsView: View {
    @Environment(Monitor.self) var m
    @AppStorage(MenuBarMetric.agents.key) var showAgents = MenuBarMetric.agents.defaultOn
    @AppStorage(MenuBarMetric.cpu.key) var showCPU = MenuBarMetric.cpu.defaultOn
    @AppStorage(MenuBarMetric.ram.key) var showRAM = MenuBarMetric.ram.defaultOn
    @AppStorage(MenuBarMetric.temp.key) var showTemp = MenuBarMetric.temp.defaultOn
    @AppStorage(MenuBarMetric.gpu.key) var showGPU = MenuBarMetric.gpu.defaultOn
    @AppStorage(MenuBarMetric.net.key) var showNet = MenuBarMetric.net.defaultOn
    @AppStorage(MenuBarMetric.battery.key) var showBattery = MenuBarMetric.battery.defaultOn
    @AppStorage(MenuBarMetric.limits.key) var showBarLimits = MenuBarMetric.limits.defaultOn
    @AppStorage(MenuBarDrawer.metricOrderKey) var barOrder = MenuBarMetric.defaultOrder
    @AppStorage("panel.showUsage") var showUsage = true
    @AppStorage(PrefKey.showLimits) var showLimits = true
    @AppStorage("panel.showActivity") var showActivity = true
    @AppStorage("agents.showRecentSection") var showRecentSection = true
    @AppStorage("agents.showHistorySection") var showHistorySection = true
    @AppStorage("panel.density") var densityRawValue = PanelDensity.normal.rawValue
    @AppStorage("appearance.theme") var appearanceThemeRaw = PanelTheme.system.rawValue
    @AppStorage(PrefKey.accentHex) var accentHex = PrefKey.defaultAccentHex
    @AppStorage("profiles.active") var activeProfile = "custom"
    @AppStorage("profiles.work") var workProfileData = ""
    @AppStorage("profiles.monitoring") var monitoringProfileData = ""
    @AppStorage(GlobalHotKey.defaultsKey) var hotkey = GlobalHotKey.defaultPreset
    @AppStorage(MicMute.hotkeyKey) var micHotkey = MicMute.defaultPreset
    @AppStorage(ShortcutsOverlay.holdKey) var holdCommand = true
    @AppStorage("settings.section") var sectionRaw = SettingsSection.general.rawValue
    @AppStorage(MenuBarStyle.defaultsKey) var barStyle = MenuBarStyle.labeled.rawValue
    @AppStorage(MenuBarDrawer.colorDotKey) var colorDot = false
    @AppStorage(PanelWidth.defaultsKey) var panelWidth = PanelWidth.normal.rawValue
    @AppStorage(TextSize.defaultsKey) var textSize = TextSize.normal.rawValue
    @AppStorage(TabLayout.orderKey) var tabOrder = ""
    @AppStorage(TabLayout.hiddenKey) var hiddenTabs = ""
    @AppStorage(TabLayout.startKey) var startTab = TabLayout.lastUsed
    @AppStorage(TabLayout.shortcutsKey) var tabShortcuts = false
    @ObservedObject var hook = ClaudeHookStore.shared
    @ObservedObject var approvalStore = ApprovalStore.shared
    @ObservedObject var updates = UpdateStore.shared
    @AppStorage(WidgetExport.enabledKey) var widgetExport = false
    @StateObject var widgetNote = Box<String?>(nil)
    @StateObject var login = Box(SMAppService.mainApp.status == .enabled)
    @StateObject var loginErr = Box<String?>(nil)
    @StateObject var savedProfile = Box<String?>(nil)
    @StateObject var transferNote = Box<String?>(nil)
    @StateObject var language = Box(AppLanguage.current.rawValue)
    @StateObject var languageChanged = Box(false)

    /// A secção deste separador (cada separador da janela tem a sua vista).
    let section: SettingsSection

    var body: some View {
        VStack(alignment: .leading, spacing: DS.lg + 4) {
            switch section {
            case .general: generalSection
            case .menuBar: menuBarSection
            case .panel: panelSection
            case .alerts: alertsSection
            case .claudeCode: claudeCodeSection
            case .energy: energySection
            case .iphone: iphoneSection
            case .rules: RulesSettings(store: .shared)
            }
        }
        .padding(.horizontal, DS.lg + 4).padding(.top, DS.lg).padding(.bottom, DS.lg + 4)
        .frame(width: SettingsSection.contentWidth, alignment: .topLeading)
        .onChange(of: currentSnapshot) { _, _ in savedProfile.value = nil }
    }

    /// Bindings para as definições guardadas no Monitor.
    var bm: Bindable<Monitor> { Bindable(m) }

    /// Diz porque é que os limites do Claude não aparecem, quando não aparecem.
    private var limitsSubtitle: String {
        switch m.claudeLimitsStatus {
        case .signedOut?: return m.claudeLimits == nil ? "Claude: inicia sessão no Claude Code (claude → /login)" : "% usada e quando renova"
        case .notInstalled?: return "Claude: precisa do Claude Code instalado"
        default: return "% usada e quando renova"
        }
    }

    // MARK: Geral

    @ViewBuilder private var generalSection: some View {
        SettingsCard {
            SettingRow(title: "Atualizar a cada") {
                Picker("Atualizar a cada", selection: bm.refreshInterval) {
                    Text("1 s").tag(1.0); Text("2 s").tag(2.0); Text("5 s").tag(5.0)
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            RowDivider()
            SettingRow(title: "Abrir ao iniciar sessão", subtitle: loginErr.value) {
                Toggle("Abrir ao iniciar sessão", isOn: Binding(
                    get: { login.value },
                    set: { on in
                        do {
                            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            login.value = on; loginErr.value = nil
                        } catch { loginErr.value = error.localizedDescription }
                    })).toggleStyle(.switch).controlSize(.small).labelsHidden()
            }
            RowDivider()
            SettingRow(title: "Idioma") {
                HStack(spacing: DS.sm) {
                    if language.value != AppLanguage.current.rawValue || languageChanged.value {
                        Button("Reabrir para aplicar") { AppLanguage.relaunch() }.buttonStyle(.link)
                    }
                    Picker("Idioma", selection: Binding(get: { language.value }, set: {
                        language.value = $0
                        (AppLanguage(rawValue: $0) ?? .system).apply()
                        languageChanged.value = true
                    })) {
                        ForEach(AppLanguage.allCases) { Text(L($0.title)).tag($0.rawValue) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
        }
        SettingsCard(title: "Notificações") {
            ToggleRow(title: "Notificações", subtitle: "Ao terminar e quando precisa de ti", isOn: bm.notifyOnFinish)
            if m.notifyOnFinish {
                RowDivider()
                SettingRow(title: "Avisar ao terminar", subtitle: "Só tarefas com pelo menos") {
                    Picker("Avisar ao terminar", selection: bm.finishMinMinutes) {
                        Text("Todas").tag(0.0); Text("1 min").tag(1.0); Text("2 min").tag(2.0); Text("5 min").tag(5.0)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
        }
        SettingsCard(title: "Atalhos") {
            SettingRow(title: "Abrir o painel", subtitle: "Funciona em qualquer app") {
                Picker("Abrir o painel", selection: $hotkey) {
                    Text("Desligado").tag("off")
                    ForEach(GlobalHotKey.presets, id: \.key) { p in Text(L(p.combo.label)).tag(p.key) }
                }
                .labelsHidden().frame(width: 120)
            }
            RowDivider()
            SettingRow(title: "Silenciar o microfone", subtitle: "Atalho global, para chamadas") {
                Picker("Silenciar o microfone", selection: $micHotkey) {
                    Text("Desligado").tag("off")
                    ForEach(MicMute.presets, id: \.key) { p in Text(p.combo.label).tag(p.key) }
                }
                .labelsHidden().frame(width: 120)
            }
            RowDivider()
            ToggleRow(title: "Atalhos da app da frente", subtitle: "Segurar ⌘ 1 s, ou ⌃⌥/", isOn: $holdCommand)
        }
        SettingsCard(title: "Perfis", footer: "Aplica Trabalho ou Monitorização e guarda aqui as alterações feitas.") {
            SettingRow(title: "Perfil atual") {
                HStack(spacing: DS.sm) {
                    if activeProfile != "custom" {
                        Button(L(savedProfile.value == activeProfile ? "Perfil guardado" : "Guardar alterações no perfil")) { saveActiveProfile() }
                            .controlSize(.small)
                    }
                    Picker("Perfil atual", selection: Binding(get: { activeProfile }, set: { selectProfile($0) })) {
                        Text("Manual").tag("custom")
                        Text("Trabalho").tag("work")
                        Text("Monitorização").tag("monitoring")
                    }
                    .labelsHidden().frame(width: 140)
                }
            }
        }
        SettingsCard {
            ToggleRow(title: "Procurar atualizações", subtitle: "Uma vez por dia, no GitHub",
                      isOn: Binding(get: { updates.enabled }, set: { updates.enabled = $0 }))
            RowDivider()
            SettingRow(title: "Definições noutro Mac", subtitle: transferNote.value ?? "Um ficheiro com as tuas escolhas, sem histórico") {
                HStack(spacing: DS.sm) {
                    Button("Exportar…") { Task { transferNote.value = await SettingsFiles.exportSettings() } }
                    Button("Importar…") { Task { transferNote.value = await SettingsFiles.importSettings(into: m) } }
                }
                .controlSize(.small)
            }
        }
        aboutLine
    }

    /// A versão e o link para o código, discretos, no fim do Geral.
    private var aboutLine: some View {
        HStack(spacing: DS.sm) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 18, height: 18).accessibilityHidden(true)
            Text(String(localized: "AgentStats \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")"))
                .font(DS.meta).foregroundStyle(Color.text3)
            if let available = updates.available {
                Button(String(localized: "Versão \(available.version) disponível")) { updates.openPage() }
                    .buttonStyle(.link).font(DS.meta)
            }
            Spacer()
            Link("Código no GitHub", destination: URL(string: "https://github.com/HamiltonPrado/agentstats")!)
                .font(DS.meta)
        }
        .padding(.horizontal, DS.md)
    }

    // MARK: Barra de menus

    @ViewBuilder private var menuBarSection: some View {
        SettingsCard {
            HStack {
                Spacer()
                MenuBarLabel()
                    .padding(.horizontal, DS.sm).padding(.vertical, DS.xs)
                    .background(RoundedRectangle(cornerRadius: DS.rSmall, style: .continuous).fill(DS.raised))
                    .help("Pré-visualização")
                Spacer()
            }
            .padding(.vertical, DS.md)
            RowDivider()
            SettingRow(title: "Estilo") {
                Picker("Estilo", selection: $barStyle) {
                    ForEach(MenuBarStyle.allCases) { Text(L($0.title)).tag($0.rawValue) }
                }
                .labelsHidden().fixedSize()
            }
            RowDivider()
            ToggleRow(title: "Ponto dos agentes a cores", subtitle: "Verde a trabalhar, vermelho quando precisa de ti", isOn: $colorDot)
        }
        SettingsCard(title: "Métricas", footer: "Arrasta para mudar a ordem.") {
            ForEach(Array(orderedMetrics.enumerated()), id: \.element.id) { index, metric in
                if index > 0 { RowDivider() }
                orderRow(icon: metric.icon, title: metric.title, subtitle: metric.subtitle,
                         isOn: metric.isEnabled, first: index == 0, last: index == orderedMetrics.count - 1,
                         move: { moveMetric(from: index, by: $0) })
                    .draggable(metric.id)
                    .dropDestination(for: String.self) { items, _ in moveMetric(items.first, to: metric.id) }
            }
        }
    }

    // MARK: Painel

    @ViewBuilder private var panelSection: some View {
        SettingsCard(title: "Aspeto") {
            SettingRow(title: "Tema") {
                Picker("Tema", selection: $appearanceThemeRaw) {
                    ForEach(PanelTheme.allCases) { Text(L($0.title)).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            RowDivider()
            SettingRow(title: "Cor de destaque") {
                ColorPicker("Cor de destaque", selection: accentColorBinding, supportsOpacity: false).labelsHidden()
            }
            RowDivider()
            SettingRow(title: "Largura") {
                Picker("Largura", selection: $panelWidth) {
                    ForEach(PanelWidth.allCases) { Text(L($0.title)).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            RowDivider()
            SettingRow(title: "Tamanho do texto") {
                Picker("Tamanho do texto", selection: $textSize) {
                    ForEach(TextSize.allCases) { Text(L($0.title)).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
            RowDivider()
            SettingRow(title: "Densidade") {
                Picker("Densidade", selection: $densityRawValue) {
                    ForEach(PanelDensity.allCases) { Text(L($0.title)).tag($0.rawValue) }
                }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            }
        }
        SettingsCard(title: "Agentes") {
            ToggleRow(title: "Limites do plano", subtitle: limitsSubtitle, isOn: $showLimits)
            RowDivider()
            ToggleRow(title: "Utilização de tokens", subtitle: "Resumo diário e semanal", isOn: $showUsage)
            RowDivider()
            ToggleRow(title: "Atividade nas últimas 24 h", isOn: $showActivity)
            RowDivider()
            ToggleRow(title: "Sessões recentes", isOn: $showRecentSection)
            RowDivider()
            ToggleRow(title: "Histórico de agentes", isOn: $showHistorySection)
        }
        SettingsCard(title: "Tempo") {
            MeetingSettingRow(store: .shared)
        }
        SettingsCard(title: "Separadores", footer: "Arrasta para mudar a ordem.") {
            let all = TabLayout.order(tabOrder)
            let shown = TabLayout.visible(order: tabOrder, hidden: hiddenTabs)
            ForEach(Array(all.enumerated()), id: \.element) { index, tab in
                if index > 0 { RowDivider() }
                orderRow(icon: tab.icon, title: tab.title, subtitle: nil,
                         isOn: Binding(get: { shown.contains(tab) },
                                       set: { _ in hiddenTabs = TabLayout.toggled(hidden: hiddenTabs, tab, order: tabOrder) }),
                         first: index == 0, last: index == all.count - 1, locked: shown == [tab],
                         move: { tabOrder = TabLayout.moved(order: tabOrder, tab, by: $0) })
                    .draggable(tab.rawValue)
                    .dropDestination(for: String.self) { items, _ in
                        guard let raw = items.first, let dragged = Tab(rawValue: raw) else { return false }
                        tabOrder = TabLayout.moving(order: tabOrder, dragged, to: tab)
                        return true
                    }
            }
            RowDivider()
            SettingRow(title: "Abrir em") {
                Picker("Abrir em", selection: $startTab) {
                    Text("Último usado").tag(TabLayout.lastUsed)
                    ForEach(shown) { Text(L($0.title)).tag($0.rawValue) }
                }
                .labelsHidden().fixedSize()
            }
            RowDivider()
            ToggleRow(title: "Atalhos para cada separador",
                      subtitle: String(localized: "⌥⌘1 a ⌥⌘\(shown.count), pela ordem acima. Funcionam em qualquer app"),
                      isOn: $tabShortcuts)
        }
    }

    // MARK: Alertas

    @ViewBuilder private var alertsSection: some View {
        SettingsCard(title: "Sistema", footer: "A CPU e a memória avisam depois de 20 s acima do limite.") {
            alertRow("CPU alta", nil, bm.cpuAlertEnabled, m.cpuAlertEnabled) {
                limit("Limite da CPU", bm.cpuThreshold, in: 0.5...0.99, step: 0.01) { Fmt.pct($0) }
            }
            RowDivider()
            alertRow("Temperatura alta", "Máximo da CPU", bm.tempAlertEnabled, m.tempAlertEnabled) {
                limit("Limite da temperatura", bm.tempThreshold, in: 60...105, step: 1) { Fmt.num($0, 0) + "°" }
            }
            RowDivider()
            alertRow("Memória alta", nil, bm.memoryAlertEnabled, m.memoryAlertEnabled) {
                limit("Limite da memória", bm.memoryThreshold, in: 0.6...0.99, step: 0.01) { Fmt.pct($0) }
            }
            RowDivider()
            alertRow("Pouco espaço em disco", nil, bm.diskAlertEnabled, m.diskAlertEnabled) {
                // Guarda-se a fração usada; aqui escolhe-se o espaço livre, que é como se pensa.
                limit("Espaço livre mínimo", Binding(get: { 1 - m.diskThreshold }, set: { m.diskThreshold = 1 - $0 }),
                      in: 0.01...0.3, step: 0.01) { String(localized: "\(Fmt.pct($0)) livre") }
            }
            RowDivider()
            alertRow("Bateria fraca", "Só sem carregador ligado", bm.batteryAlertEnabled, m.batteryAlertEnabled) {
                limit("Limite da bateria", bm.batteryThreshold, in: 0.05...0.5, step: 0.01) { Fmt.pct($0) }
            }
        }
        SettingsCard(title: "Agentes") {
            alertRow("Limites do plano", "Claude e Codex: avisa também aos 90% e quando renova", bm.limitAlertsEnabled, m.limitAlertsEnabled) {
                limit("Avisar aos", bm.limitAlertLevel, in: 50...95, step: 5) { Fmt.num($0, 0) + "%" }
            }
            RowDivider()
            alertRow("Lembretes de espera", "Avisa se um agente continuar à espera", bm.waitingAlertEnabled, m.waitingAlertEnabled) {
                limit("Lembrar após", bm.waitingAlertMinutes, in: 1...60, step: 1) { Fmt.num($0, 0) + " min" }
            }
        }
        SettingsCard(title: "Custo", footer: "Estimado a preços de API.") {
            alertRow("Orçamento de custo", "Avisa aos 80% e aos 100%", bm.budgetEnabled, m.budgetEnabled) {
                VStack(spacing: DS.sm) {
                    SettingRow(title: "Período", dimmed: true) {
                        Picker("Período", selection: bm.budgetPeriod) {
                            ForEach(Budget.Period.allCases) { Text(L($0.title)).tag($0) }
                        }
                        .pickerStyle(.segmented).labelsHidden().fixedSize()
                    }
                    .padding(.horizontal, -DS.md)
                    limit("Orçamento", bm.budgetAmount, in: 1...200, step: 1) { "$" + Fmt.num($0, 0) }
                }
            }
            RowDivider()
            ToggleRow(title: "Resumo semanal", subtitle: "Tokens, custo e projetos da semana, numa notificação", isOn: bm.weeklySummaryEnabled)
        }
    }

    /// Um alerta: o interruptor e, quando está ligado, o limite por baixo (na mesma linha do cartão).
    private func alertRow<Extra: View>(_ title: String, _ subtitle: String?, _ isOn: Binding<Bool>, _ on: Bool,
                                       @ViewBuilder extra: () -> Extra) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ToggleRow(title: title, subtitle: subtitle, isOn: isOn)
            if on {
                extra()
                    .padding(.horizontal, DS.md).padding(.bottom, DS.sm + 2)
            }
        }
    }

    // MARK: Claude Code

    private var hookNeedsAction: Bool { hook.state == .stale || hook.state == .unreadable }

    private var hookSubtitle: String {
        switch hook.state {
        case .noClaude: "O Claude Code não está instalado"
        case .off: "Deteta melhor os pedidos de aprovação"
        case .on: "Ligada: os pedidos de aprovação chegam logo"
        case .stale: "Aponta para uma cópia da app que já não existe"
        case .unreadable: "O ~/.claude/settings.json não é JSON válido; não lhe mexo"
        }
    }

    private var approvalsSubtitle: String {
        hook.approvals == .stale ? "Aponta para uma cópia da app que já não existe. Liga outra vez para reparar"
            : "Aprova ou recusa cada comando sem ir ao terminal"
    }

    @ViewBuilder private var claudeCodeSection: some View {
        SettingsCard(footer: "Cada opção junta uma entrada ao ~/.claude/settings.json, com cópia de segurança ao lado. Desligar tira só essa entrada.") {
            SettingRow(title: "Ligação ao Claude Code", subtitle: hookSubtitle) {
                switch hook.state {
                case .off: Button("Ligar") { hook.set(true) }
                case .stale: Button("Reparar") { hook.set(true) }
                case .on: Button("Desligar") { hook.set(false) }
                case .noClaude, .unreadable: EmptyView()
                }
            }
            if hook.approvals != .noClaude && hook.approvals != .unreadable {
                RowDivider()
                ToggleRow(title: "Aprovar pedidos no painel", subtitle: approvalsSubtitle, isOn: Binding(
                    get: { hook.approvals == .on },
                    set: { on in if !on || ApprovalStore.confirmTurningOn() { hook.setApprovals(on) } }))
            }
            if hook.approvals == .on && approvalStore.problem {
                RowDivider()
                HStack(spacing: DS.md) {
                    Text("Não consigo receber os pedidos. Entretanto, responde no Claude Code.")
                        .font(DS.meta).foregroundStyle(Color.waitingText).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: DS.sm)
                    Button("Tentar outra vez") { hook.refresh(); approvalStore.check() }
                }
                .padding(DS.md)
            }
            if let message = hook.message {
                RowDivider()
                Text(L(message)).font(DS.meta).foregroundStyle(Color.waitingText).padding(DS.md)
            }
        }
        .onAppear { hook.refresh(); approvalStore.check() }
        ApprovalLogCard()
    }

    // MARK: Energia

    private var keepAwakeSubtitle: String {
        guard m.keepAwake else { return L("Termina automaticamente após o período") }
        return L(m.keepDisplayOn ? "Agora: o Mac e o ecrã ficam acordados" : "Agora: o Mac fica acordado; o ecrã pode apagar-se")
    }

    @ViewBuilder private var energySection: some View {
        SettingsCard(title: "Agentes") {
            ToggleRow(title: "Acordado com agentes a trabalhar",
                      subtitle: m.holdingForAgents ? "Agora a manter acordado" : "Até 3 min depois de pararem; o ecrã pode desligar-se",
                      isOn: bm.keepAwakeForAgents)
        }
        SettingsCard(title: "Manual") {
            ToggleRow(title: "Manter o Mac acordado", subtitle: keepAwakeSubtitle,
                      isOn: Binding(get: { m.keepAwake }, set: { m.keepAwake = $0 }))
            if m.keepAwake {
                RowDivider()
                SettingRow(title: "Duração") {
                    Picker("Duração", selection: bm.keepAwakeMinutes) {
                        Text("30 min").tag(30.0); Text("1 hora").tag(60.0)
                        Text("2 horas").tag(120.0); Text("Sem limite").tag(0.0)
                    }
                    .labelsHidden().fixedSize()
                }
            }
            RowDivider()
            ToggleRow(title: "Manter também o ecrã ligado", subtitle: "O ecrã não se apaga enquanto o Mac estiver acordado", isOn: bm.keepDisplayOn)
        }
    }

    // MARK: Widget no iPhone

    @ViewBuilder private var iphoneSection: some View {
        SettingsCard(footer: "Só vão números (CPU, memória, temperatura, bateria, agentes, tokens e limites): nada de títulos nem pastas. Desligar apaga o ficheiro do iCloud.") {
            ToggleRow(title: "Métricas no iCloud", subtitle: "Para um widget da app Scriptable, de minuto a minuto", isOn: Binding(
                get: { widgetExport },
                set: { on in
                    widgetExport = on
                    if on {
                        m.exportForWidgetNow()
                        WidgetExport.syncScript()
                        widgetNote.value = WidgetExport.bundledScript == nil ? L("Não consegui pôr o script no iCloud.") : nil
                    } else {
                        WidgetExport.remove()
                        widgetNote.value = nil
                    }
                }))
            if widgetExport {
                RowDivider()
                SettingRow(title: "AgentStats.json", subtitle: widgetNote.value ?? widgetHowTo) {
                    Button("Mostrar no Finder") { Finder.reveal([WidgetExport.destination()]) }.controlSize(.small)
                }
            } else if !WidgetExport.iCloudAvailable {
                RowDivider()
                Text("O iCloud Drive não está ligado neste Mac.").font(DS.meta).foregroundStyle(Color.attentionText).padding(DS.md)
            }
        }
    }
}
