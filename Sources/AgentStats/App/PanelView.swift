import SwiftUI
import AppKit

enum Tab: String, CaseIterable, Identifiable {
    case agents, system, processes, audio, clipboard, capture, time, tools, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .agents: return "Agentes"
        case .system: return "Sistema"
        case .processes: return "Processos"
        case .audio: return "Áudio"
        case .clipboard: return "Clipboard"
        case .capture: return "Captura"
        case .time: return "Tempo"
        case .tools: return "Ferramentas"
        case .settings: return "Definições"
        }
    }
    var icon: String {
        switch self {
        case .agents: return "terminal"
        case .system: return "gauge.with.needle"
        case .processes: return "list.bullet"
        case .audio: return "speaker.wave.2"
        case .clipboard: return "list.clipboard"
        case .capture: return "camera.viewfinder"
        case .time: return "timer"
        case .tools: return "wrench.and.screwdriver"
        case .settings: return "gearshape"
        }
    }
    static let main: [Tab] = [.agents, .system, .processes, .audio, .clipboard, .capture, .time, .tools]
}

struct PanelView: View {
    @Environment(Monitor.self) private var m
    @ObservedObject private var updates = UpdateStore.shared
    @ObservedObject private var stuckApps = UnresponsiveStore.shared
    @Environment(\.colorScheme) private var scheme
    @AppStorage("panel.tab2") private var storedTab: Tab = .agents
    @AppStorage("appearance.theme") private var themeRawValue = PanelTheme.system.rawValue
    @AppStorage(PrefKey.accentHex) private var accentHex = PrefKey.defaultAccentHex
    @AppStorage(TextSize.defaultsKey) private var textSizeRaw = TextSize.normal.rawValue
    @AppStorage(PanelWidth.defaultsKey) private var panelWidthRaw = PanelWidth.normal.rawValue
    @AppStorage(TabLayout.orderKey) private var tabOrder = ""
    @AppStorage(TabLayout.hiddenKey) private var hiddenTabs = ""
    var forcedTab: Tab? = nil
    /// Para as capturas: a paleta de comandos aberta.
    var forcedPalette = false
    var scrollable = true
    @StateObject private var contentHeight = Box<CGFloat>(300)
    /// A paleta de comandos (⌘K) aberta no lugar do conteúdo.
    @StateObject private var palette = Box(false)
    @StateObject private var updateCopied = Box(false)
    static var width: CGFloat { PanelWidth.current.points }
    static let maxContentHeight: CGFloat = 480

    private var tab: Tab { forcedTab ?? storedTab }
    private var selectedTheme: PanelTheme { PanelTheme(rawValue: themeRawValue) ?? .system }
    private var effectiveScheme: ColorScheme { selectedTheme.colorScheme ?? scheme }
    private var accentColor: Color { Color(hexRGB: accentHex) }

    var body: some View {
        VStack(spacing: 0) {
            header
                .background { keyboardShortcuts }
            if !m.activeAlerts.isEmpty { AlertBanner(alerts: m.activeAlerts).padding(.horizontal, DS.md).padding(.bottom, DS.sm) }
            if !stuckApps.stuck.isEmpty { UnresponsiveBanner(store: stuckApps).padding(.horizontal, DS.md).padding(.bottom, DS.sm) }
            Divider().opacity(0.6)
            if palette.value || forcedPalette {
                CommandPalette(commands: PaletteCatalog.all(go: { select($0) }, close: { AppState.controller?.closePanel() }),
                               content: PaletteCatalog.content(sessions: m.sessions, clipboard: .shared),
                               initialQuery: forcedPalette ? ProcessInfo.processInfo.environment["AGENTSTATS_PALETTE_QUERY"] ?? "" : "",
                               dismiss: { palette.value = false })
            } else if scrollable {
                ScrollView {
                    content.padding(DS.md)
                        .background(GeometryReader { g in
                            Color.clear.preference(key: ContentHeightKey.self, value: g.size.height)
                        })
                        // Espaço para o esbatido de baixo: no fim do scroll, o último cartão lê-se inteiro.
                        .padding(.bottom, contentHeight.value > Self.maxContentHeight ? DS.md : 0)
                }
                // Sem barra de scroll visível: com "Mostrar barras de deslocamento: Sempre" (ou um rato
                // ligado) a barra ocupava ~14 pt à direita e o conteúdo ficava encostado à esquerda.
                // O scroll continua a funcionar com trackpad e roda do rato.
                .scrollIndicators(.never)
                .frame(height: min(max(contentHeight.value, 80), Self.maxContentHeight))
                // Quando há mais para baixo, o conteúdo esbate-se antes da barra de separadores em vez
                // de ficar cortado rente a ela (parecia que passava por baixo).
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: contentHeight.value > Self.maxContentHeight ? 24 : 0)
                    }
                }
                .onPreferenceChange(ContentHeightKey.self) { h in
                    let snapped = (h / 8).rounded(.up) * 8
                    if snapped != contentHeight.value { contentHeight.value = snapped }
                }
            } else {
                content.padding(DS.md)
            }
            // Os separadores em baixo, numa barra flutuante, como uma dock.
            if tab != .settings && !palette.value && !forcedPalette { tabBar.padding(.horizontal, DS.md).padding(.top, DS.sm).padding(.bottom, DS.sm) }
            if updates.available != nil {
                Divider().opacity(0.6)
                updateBar
            }
        }
        // As fontes da escala DS são lidas quando cada vista se desenha: ao mudar o tamanho do texto,
        // reconstrói-se o painel para todas as vistas as voltarem a ler.
        // O mesmo para a cor de destaque (`Color.appAccent`).
        .id(textSizeRaw + accentHex)
        .frame(width: (PanelWidth(rawValue: panelWidthRaw) ?? .normal).points)
        .environment(\.agentAccentColor, accentColor)
        // Uma regra para os botões: pílulas. Os que têm estilo próprio (ícones, links, mosaicos) não mudam.
        .buttonStyle(PillButtonStyle())
        .tint(accentColor)
        // Opaco: com a translucidez do popover, o fundo ficava cinzento sobre janelas escuras.
        // Já arredondado como o popover, que não garante recortar o conteúdo; só a seta fica translúcida.
        // Vidro: o painel deixa passar um pouco do material da popover (desfocado), sem perder o contraste do texto.
        .background(RoundedRectangle(cornerRadius: DS.rPanel, style: .continuous).fill(Color.panel.opacity(DS.panelOpacity)))
        .preferredColorScheme(selectedTheme.colorScheme)
    }

    @ViewBuilder private var content: some View {
        switch tab {
        case .agents: AgentsView()
        case .system: SystemView()
        case .processes: ProcessesView()
        case .audio: AudioView()
        case .clipboard: ClipboardView(store: .shared)
        case .capture: CaptureView(store: .shared)
        case .time: TimeView(timer: .shared, clock: .shared)
        case .tools: ToolsView()
        case .settings: SettingsInPanel()
        }
    }

    // MARK: Cabeçalho

    private var header: some View {
        HStack(spacing: DS.sm) {
            AppLogo().frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 2) {
                // O nome do separador: a barra só tem ícones.
                Text(L(tab.title)).font(.system(size: 15 * TextSize.current.scale, weight: .semibold))
                statusLine
            }
            // Primeiro o título e o estado, depois o espaço livre (senão o Spacer ficava com metade).
            .layoutPriority(1)
            Spacer(minLength: DS.xs)
            if tab == .settings {
                IconButton(systemName: "xmark", help: "Fechar definições") { storedTab = .agents }
            } else {
                IconButton(systemName: palette.value ? "xmark" : "magnifyingglass",
                           help: palette.value ? "Fechar a procura" : "Procurar ferramentas e ações  ⌘K") { palette.value.toggle() }
                IconButton(systemName: "gearshape", help: "Definições  ⌘,") { AppState.controller?.openSettings() }
                // O que estava no rodapé (uma linha inteira para dois ícones) passa para este menu.
                Menu {
                    Button("Abrir Monitor de Atividade") {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                    }
                    Divider()
                    Button("Sair do AgentStats") { NSApp.terminate(nil) }.keyboardShortcut("q")
                } label: {
                    Image(systemName: "ellipsis").font(DS.body)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .tint(Color.text2)
                .frame(width: 24, height: 24)
                .help("Mais")
                .accessibilityLabel(L("Mais"))
            }
        }
        .padding(.horizontal, DS.md).padding(.top, DS.md).padding(.bottom, DS.md)
    }

    private var statusLine: some View {
        let working = m.workingCount
        let waiting = m.sessions.filter { $0.state == .waitingUser }.count
        let attention = m.needsAttentionCount
        let (text, kind): (String, StatusKind) =
            attention > 0 ? (attention == 1 ? String(localized: "\(attention) precisa de ti") : String(localized: "\(attention) precisam de ti"), .attention)
            : working > 0 ? (working == 1 ? String(localized: "\(working) agente a trabalhar") : String(localized: "\(working) agentes a trabalhar"), .working)
            : waiting > 0 ? (String(localized: "\(waiting) à tua espera"), .waiting)
            : ("Nenhum agente a trabalhar", .idle)
        // Ao lado do estado, o que o separador aberto não mostra: no Sistema a CPU e a temperatura
        // já estão nos cartões, por isso aí vai há quanto tempo o Mac está ligado, e o chip (era o rodapé).
        var vitals = "CPU " + Fmt.pct(m.cpu.total)
        if let t = m.temps?.cpuMax { vitals += " · " + Fmt.num(t, 0) + "°" }
        if tab == .system {
            vitals = String(localized: "ligado há \(Fmt.duration(m.uptime))") + " · " + m.machine.replacingOccurrences(of: "Apple ", with: "")
        }
        // Clicável: com agentes leva aos Agentes (o que precisa de ti está no topo); sem nenhum, ao Sistema.
        let destination: Tab = kind == .idle ? .system : .agents
        return Button { palette.value = false; select(destination) } label: {
            HStack(spacing: DS.sm) {
                // Só o estado dos agentes vai no "chip" com a cor dele; a CPU e a temperatura ficam ao lado, neutras.
                HStack(spacing: 5) {
                    StatusDot(kind)
                    Text(L(text)).font(DS.meta.weight(.medium))
                        .foregroundStyle(kind == .attention ? Color.attentionText : kind == .working ? Color.workingText : Color.text2)
                        .lineLimit(1)
                }
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(Capsule().fill(kind == .idle ? DS.raised : kind.color.opacity(effectiveScheme == .dark ? 0.2 : 0.12)))
                .fixedSize()            // o estado lê-se sempre inteiro; o que encolhe é a CPU ao lado
                .layoutPriority(1)
                // Com pouco espaço, encolhe por passos (sem "…"): tudo, só a primeira parte, nada.
                ViewThatFits(in: .horizontal) {
                    Text(vitals)
                    Text(vitals.components(separatedBy: " · ").first ?? vitals)
                    // No Sistema, o mais curto ainda diz algo: há quanto tempo está ligado, com um ícone.
                    HStack(spacing: 3) {
                        Image(systemName: "power").imageScale(.small)
                        Text(Fmt.duration(m.uptime))
                    }
                    .help(String(localized: "ligado há \(Fmt.duration(m.uptime))"))
                    .opacity(tab == .system ? 1 : 0)
                    Color.clear.frame(width: 0, height: 0)
                }
                .font(DS.meta.monospacedDigit()).foregroundStyle(Color.text3).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Já no sítio: não se clica, mas também não se desativa (o `disabled` desbotava o aviso "precisa de ti").
        .allowsHitTesting(tab != destination || palette.value)
        .help(L(destination == .agents ? "Ver os agentes" : "Ver o sistema"))
    }

    // MARK: Teclado

    /// Atalhos dentro do painel, como numa janela do macOS. Botões invisíveis: só servem o teclado.
    @ViewBuilder private var keyboardShortcuts: some View {
        let tabs = TabLayout.visible(order: tabOrder, hidden: hiddenTabs)
        ZStack {
            ForEach(Array(tabs.prefix(9).enumerated()), id: \.offset) { i, t in
                Button("") { select(t) }.keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: .command)
            }
            Button("") { step(tabs, by: -1) }.keyboardShortcut("[", modifiers: .command)
            Button("") { step(tabs, by: 1) }.keyboardShortcut("]", modifiers: .command)
            Button("") { AppState.controller?.openSettings() }.keyboardShortcut(",", modifiers: .command)
            Button("") { palette.value.toggle() }.keyboardShortcut("k", modifiers: .command)
            Button("") { AppState.controller?.closePanel() }.keyboardShortcut("w", modifiers: .command)
            Button("") { NSApp.terminate(nil) }.keyboardShortcut("q", modifiers: .command)
        }
        .buttonStyle(.plain)
        .frame(width: 0, height: 0)
        .opacity(0)
        .accessibilityHidden(true)
    }

    private func select(_ t: Tab) { withAnimation(Motion.ease(0.16)) { storedTab = t } }

    private func step(_ tabs: [Tab], by offset: Int) {
        guard !tabs.isEmpty else { return }
        let i = tabs.firstIndex(of: tab) ?? 0
        select(tabs[(i + offset + tabs.count) % tabs.count])
    }

    // MARK: Separadores

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(TabLayout.visible(order: tabOrder, hidden: hiddenTabs)) { t in
                Button { withAnimation(Motion.ease(0.16)) { storedTab = t } } label: {
                    // Só o ícone, numa caixa fixa: os símbolos têm larguras diferentes e assim ficam todos
                    // centrados. O ponto de estado fica sobreposto, sem mexer na centragem.
                    Image(systemName: t.icon)
                        .font(.system(size: 15 * TextSize.current.scale, weight: tab == t ? .semibold : .regular))
                        .frame(width: 22, height: 22)
                        .overlay(alignment: .topTrailing) {
                            if t == .agents, let kind = agentsBadge {
                                StatusDot(kind, size: 7).offset(x: 6, y: -2)
                            }
                        }
                        .foregroundStyle(tab == t ? accentColor : Color.text2)
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(tab == t ? accentColor.opacity(effectiveScheme == .dark ? 0.22 : 0.14) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Sem texto visível, o nome tem de vir na dica e no VoiceOver.
                .help(L(t.title + (TabLayout.visible(order: tabOrder, hidden: hiddenTabs).firstIndex(of: t).map { $0 < 9 ? "  ⌘\($0 + 1)" : "" } ?? "")))
                .accessibilityLabel(L(t.title))
                .accessibilityValue(t == .agents ? agentsBadgeDescription : "")
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(DS.card)
                .shadow(color: DS.cardShadow, radius: 8, y: 2)
        )
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(DS.cardEdge, lineWidth: 0.5))
    }

    private var agentsBadge: StatusKind? {
        m.needsAttentionCount > 0 ? .attention : m.workingCount > 0 ? .working : nil
    }

    private var agentsBadgeDescription: String {
        m.needsAttentionCount > 0 ? "Precisa de ti" : m.workingCount > 0 ? "A trabalhar" : ""
    }

    // MARK: Versão nova

    @ViewBuilder private var updateBar: some View {
        if let r = updates.available {
            HStack(spacing: DS.sm) {
                Image(systemName: "arrow.down.circle.fill").foregroundStyle(Color.appAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Versão \(r.version) disponível").font(DS.body.weight(.medium))
                    if UpdateCheck.installedWithHomebrew {
                        Text(L(UpdateCheck.brewCommand)).font(DS.meta.monospaced()).foregroundStyle(Color.text2)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    }
                }
                Spacer(minLength: DS.xs)
                if UpdateCheck.installedWithHomebrew {
                    Button { updates.copyBrewCommand(); flash(updateCopied) } label: {
                        if updateCopied.value { Label(L("Copiado"), systemImage: "checkmark") } else { Text("Copiar") }
                    }
                        .help("Copia o comando para o colares no Terminal")
                }
                Button("Novidades") { updates.openPage() }
                    .help("Abre a página da versão no GitHub")
            }
            .controlSize(.small)
            .padding(.horizontal, DS.md).padding(.vertical, DS.sm)
            .accessibilityElement(children: .contain)
        }
    }

    // MARK: Rodapé
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct AlertBanner: View {
    let alerts: [SystemAlert]
    var body: some View {
        VStack(alignment: .leading, spacing: DS.xs) {
            ForEach(alerts) { a in
                HStack(alignment: .firstTextBaseline, spacing: DS.sm) {
                    Image(systemName: a.kind == .cpu ? "cpu" : a.kind == .temp ? "thermometer.high" : a.kind == .memory ? "memorychip" : a.kind == .disk ? "internaldrive" : "battery.25")
                        .font(DS.body).foregroundStyle(Color.attentionText).frame(width: 16)
                    Text("\(a.kind.label) · \(a.value)")
                        .font(DS.body.weight(.medium))
                        .fixedSize().layoutPriority(1)   // o valor nunca quebra; o processo é que encolhe
                    if let d = a.detail {
                        Text(L(d)).font(DS.meta).foregroundStyle(Color.text2).lineLimit(1).truncationMode(.tail)
                    }
                    Spacer(minLength: 0)
                    Text(L(Fmt.ago(a.since).replacingOccurrences(of: "há ", with: "")))
                        .font(DS.meta.monospacedDigit()).foregroundStyle(Color.text3)
                }
            }
        }
        .padding(.horizontal, DS.md).padding(.vertical, DS.sm)
        .accessibilityElement(children: .combine)
        .background(RoundedRectangle(cornerRadius: DS.rControl, style: .continuous).fill(Palette.attention.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: DS.rControl, style: .continuous).strokeBorder(Palette.attention.opacity(0.35), lineWidth: 1))
    }
}

/// Ícone da app (o mesmo do Finder). O .icns tem margem à volta do corpo, por isso é ampliado
/// para o corpo ocupar o espaço todo.
struct AppLogo: View {
    private static let icon: NSImage? = Bundle.main.image(forResource: "AppIcon")
    var body: some View {
        if let icon = Self.icon {
            Image(nsImage: icon).resizable().interpolation(.high)
                .scaleEffect(1024 / 824)
        } else {
            Image(systemName: "gauge.with.needle")
                .font(DS.body).foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: DS.rSmall, style: .continuous).fill(DS.raised))
        }
    }
}
