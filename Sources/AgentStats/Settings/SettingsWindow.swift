import AppKit
import SwiftUI

/// O conteúdo de um separador das Definições, com o tema e a cor escolhidos e o fundo do painel.
struct SettingsWindowContent: View {
    let section: SettingsSection
    @AppStorage("appearance.theme") private var themeRawValue = PanelTheme.system.rawValue
    @AppStorage(PrefKey.accentHex) private var accentHex = PrefKey.defaultAccentHex

    var body: some View {
        // Tamanho fixo e igual em todos os separadores: o que não cabe desliza por dentro.
        // (Com a altura a seguir o conteúdo, a janela saltava a cada separador e, nos compridos,
        // pedia uma altura que a punha fora do ecrã.)
        ScrollView {
            SettingsView(section: section)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: SettingsSection.contentWidth, height: SettingsSection.contentHeight)
        .background(Color.panel)
            .tint(Color(hexRGB: accentHex))
            .preferredColorScheme((PanelTheme(rawValue: themeRawValue) ?? .system).colorScheme)
    }
}

/// A janela das Definições com os separadores na barra, como as definições do Safari ou do Mail.
/// A altura da janela acompanha o conteúdo de cada separador.
final class SettingsTabsController: NSTabViewController {
    private let monitor: Monitor
    /// Enquanto se juntam os separadores, o AppKit seleciona cada um: isso não é uma escolha do utilizador.
    private var ready = false

    init(monitor: Monitor) {
        self.monitor = monitor
        super.init(nibName: nil, bundle: nil)
        tabStyle = .toolbar
        transitionOptions = [.crossfade, .allowUserInteraction]
        canPropagateSelectedChildViewControllerTitle = true
        let start = SettingsSection.stored(Pref.string("settings.section") ?? "")
        for section in SettingsSection.allCases {
            let host = NSHostingController(rootView: AnyView(SettingsWindowContent(section: section).environment(monitor)))
            host.sizingOptions = []
            host.preferredContentSize = NSSize(width: SettingsSection.contentWidth, height: SettingsSection.contentHeight)
            host.title = L(section.title)
            let item = NSTabViewItem(viewController: host)
            item.label = L(section.title)
            item.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: L(section.title))
            addTabViewItem(item)
        }
        selectedTabViewItemIndex = SettingsSection.allCases.firstIndex(of: start) ?? 0
        ready = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) não é usado") }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        let index = tabView.indexOfTabViewItem(tabViewItem ?? NSTabViewItem())
        if ready, SettingsSection.allCases.indices.contains(index) { Pref.set(SettingsSection.allCases[index].rawValue, "settings.section") }
    }
}

/// No painel, as Definições apontam para a janela própria.
struct SettingsInPanel: View {
    var body: some View {
        VStack(spacing: DS.md) {
            Image(systemName: "gearshape").font(.system(size: 28 * TextSize.current.scale)).foregroundStyle(Color.text3)
            Text("As Definições abrem numa janela própria.").font(DS.body).foregroundStyle(Color.text2)
            Button("Abrir Definições") { AppState.controller?.openSettings() }
        }
        .frame(maxWidth: .infinity).padding(.vertical, DS.lg)
    }
}
