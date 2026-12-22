import SwiftUI
import AppKit

// Direção: um painel de instrumentos à noite — atento, exato, discreto.
// Superfícies em grafite neutro e opaco (o texto tem de se ler, esteja o que estiver atrás), uma só cor de destaque,
// e cor de estado apenas onde tem significado: verde a trabalhar, âmbar à espera, vermelho precisa de ti.
// Exceção: a barra do disco, colorida por categoria como a de Armazenamento do iOS.
enum DS {
    // Espaçamento: grelha de 4
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16

    // Tipo: quatro tamanhos, pesos 400 e 500, multiplicados pelo tamanho de texto escolhido
    static var meta: Font { .system(size: 11 * TextSize.current.scale) }
    static var body: Font { .system(size: 12 * TextSize.current.scale) }
    static var title: Font { .system(size: 13 * TextSize.current.scale, weight: .medium) }
    /// Números grandes: arredondados e com peso, como no Centro de Controlo.
    static var figure: Font { .system(size: 22 * TextSize.current.scale, weight: .semibold, design: .rounded).monospacedDigit() }
    static var mono: Font { .system(size: 11 * TextSize.current.scale, design: .monospaced) }

    // Raios (aninhados: interior = exterior − padding)
    static let rSmall: CGFloat = 6
    static let rControl: CGFloat = 8
    static let rCard: CGFloat = 14
    static let rPanel: CGFloat = 13

    // Superfícies (passos do mesmo neutro) e linha fina
    static let surface = Color.primary.opacity(0.04)
    static let raised = Color.primary.opacity(0.08)
    static let hairline = Color.primary.opacity(0.08)

    // Vidro e profundidade: o painel deixa ver um pouco o que está atrás (o material da popover),
    // e os cartões flutuam por cima, mais claros e com uma sombra suave.
    static let panelOpacity: Double = 0.8
    static let card = Contrast.card.color
    /// A aresta do cartão: quase invisível no claro, um brilho fino no escuro (o vidro).
    static let cardEdge = dynamic(light: NSColor.black.withAlphaComponent(0.06), dark: NSColor.white.withAlphaComponent(0.08))
    static let cardShadow = dynamic(light: NSColor.black.withAlphaComponent(0.07), dark: NSColor.black.withAlphaComponent(0.35))

    /// Uma cor com uma versão para o modo claro e outra para o escuro.
    static func dynamic(light: NSColor, dark: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil, dynamicProvider: { @Sendable appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
        }))
    }
}

/// Tamanho do texto do painel (Definições → Painel).
enum TextSize: String, CaseIterable, Identifiable {
    case small, normal, large
    static let defaultsKey = "ui.textSize"
    var id: String { rawValue }
    var title: String {
        switch self { case .small: "Pequeno"; case .normal: "Normal"; case .large: "Grande" }
    }
    var scale: CGFloat {
        switch self { case .small: 0.92; case .normal: 1; case .large: 1.12 }
    }
    static var current: TextSize {
        TextSize(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .normal
    }
}

/// Largura do painel (Definições → Painel).
enum PanelWidth: String, CaseIterable, Identifiable {
    case compact, normal, wide
    static let defaultsKey = "ui.panelWidth"
    var id: String { rawValue }
    var title: String {
        switch self { case .compact: "Compacta"; case .normal: "Normal"; case .wide: "Larga" }
    }
    var points: CGFloat {
        switch self { case .compact: 320; case .normal: 340; case .wide: 400 }
    }
    static var current: PanelWidth {
        PanelWidth(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .normal
    }
}

enum Palette {
    /// Cor de calor só quando há algo a assinalar; o normal fica neutro.
    static func heat(_ fraction: Double) -> Color { fraction > 0.85 ? .red : fraction > 0.7 ? .orange : .secondary }
    static func temp(_ c: Double) -> Color { c >= 90 ? .red : c >= 80 ? .orange : .secondary }
    static func heatText(_ fraction: Double) -> Color { fraction > 0.85 ? .attentionText : fraction > 0.7 ? .waitingText : .primary }
    static func tempText(_ c: Double) -> Color { c >= 90 ? .attentionText : c >= 80 ? .waitingText : .primary }
    static let working = Color.green
    static let waiting = Color.orange
    static let attention = Color.red
}

enum PanelDensity: String, CaseIterable, Identifiable {
    case compact, normal, detailed
    var id: String { rawValue }
    var title: String {
        switch self {
        case .compact: "Compacto"
        case .normal: "Normal"
        case .detailed: "Detalhado"
        }
    }
}

enum PanelTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: "Sistema"
        case .light: "Claro"
        case .dark: "Escuro"
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

private struct AgentAccentColorKey: EnvironmentKey {
    static let defaultValue = Color.appAccent
}

extension EnvironmentValues {
    var agentAccentColor: Color {
        get { self[AgentAccentColorKey.self] }
        set { self[AgentAccentColorKey.self] = newValue }
    }
}

extension Color {
    /// A cor de destaque escolhida nas Definições. Usar sempre esta: `Color.accentColor` é a do macOS e não
    /// segue a escolha (nem o `.tint` do painel), e misturava as duas cores no mesmo ecrã.
    static var appAccent: Color {
        Color(hexRGB: UserDefaults.standard.string(forKey: PrefKey.accentHex) ?? PrefKey.defaultAccentHex)
    }

    init(hexRGB: String) {
        let cleaned = hexRGB.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard cleaned.count == 6, let value = UInt32(cleaned, radix: 16) else {
            self = .blue
            return
        }
        self.init(.sRGB,
                  red: Double((value >> 16) & 0xFF) / 255,
                  green: Double((value >> 8) & 0xFF) / 255,
                  blue: Double(value & 0xFF) / 255,
                  opacity: 1)
    }

    var hexRGB: String {
        let rgb = NSColor(self).usingColorSpace(.deviceRGB) ?? .systemBlue
        func channel(_ value: CGFloat) -> Int {
            Int((min(max(value, 0), 1) * 255).rounded())
        }
        return String(format: "#%02X%02X%02X",
                      channel(rgb.redComponent), channel(rgb.greenComponent), channel(rgb.blueComponent))
    }
}

extension View {
    /// Cartão: superfície neutra com linha fina; `highlight` só para o que precisa de atenção.
    func cardStyle(padding: CGFloat = DS.md, highlight: Color? = nil) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: DS.rCard, style: .continuous)
                    .fill(DS.card)
                    .shadow(color: DS.cardShadow, radius: 6, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.rCard, style: .continuous)
                    .strokeBorder(highlight ?? DS.cardEdge, lineWidth: highlight == nil ? 0.5 : 1)
            )
    }
}

extension View {
    /// Um mosaico que se escolhe (os cartões do Sistema): flutua como os cartões; o escolhido tem a aresta na cor de destaque.
    func floatingTile(selected: Bool, accent: Color, radius: CGFloat = DS.rCard) -> some View {
        background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(DS.card)
                .shadow(color: DS.cardShadow, radius: selected ? 8 : 5, y: 2)
        )
        .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
            .strokeBorder(selected ? accent.opacity(0.75) : DS.cardEdge, lineWidth: selected ? 1.5 : 0.5))
    }
}

/// O mosaico elevado, com resposta ao passar o rato (antes não mudava e não parecia clicável).
private struct RaisedTile: ViewModifier {
    let height: CGFloat
    let radius: CGFloat
    @StateObject private var hover = Box(false)

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity).frame(height: height)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(hover.value ? Color.appAccent.opacity(0.14) : DS.raised))
            .contentShape(Rectangle())
            .onHover { h in withAnimation(Motion.ease(0.12)) { hover.value = h } }
    }
}

/// Animações que respeitam a opção "Reduzir movimento" do macOS.
@MainActor
enum Motion {
    static func ease(_ duration: Double) -> Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .easeOut(duration: duration)
    }
}

extension View {
    /// Um botão em mosaico: largura toda, altura fixa, fundo elevado e área de clique inteira.
    func raisedTile(height: CGFloat, radius: CGFloat = DS.rSmall) -> some View {
        modifier(RaisedTile(height: height, radius: radius))
    }
}
