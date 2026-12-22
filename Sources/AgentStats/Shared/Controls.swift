import SwiftUI
import AppKit

struct Card<Content: View>: View {
    let title: String
    let icon: String
    var trailing: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.sm) {
            HStack(spacing: DS.sm) {
                Image(systemName: icon).font(DS.body).foregroundStyle(Color.text2).frame(width: 16)
                Text(L(title)).font(DS.title)
                Spacer()
                if let trailing {
                    Text(L(trailing)).font(DS.body.monospacedDigit()).foregroundStyle(Color.text2)
                }
            }
            content
        }
        .cardStyle()
    }
}

struct SectionHeader: View {
    let title: String
    var count: Int? = nil
    var kind: StatusKind? = nil
    var body: some View {
        HStack(spacing: DS.sm) {
            if let kind { StatusDot(kind) }
            Text(L(title)).font(DS.meta.weight(.medium)).foregroundStyle(Color.text2)
            if let count { Text("\(count)").font(DS.meta.monospacedDigit()).foregroundStyle(Color.text3) }
            Spacer()
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct StatRow: View {
    let label: String
    let value: String
    /// Amostra da legenda, quando a linha corresponde a uma série de um gráfico.
    var swatch: Color? = nil
    var valueColor: Color = .primary
    var body: some View {
        HStack(spacing: DS.sm) {
            if let swatch { RoundedRectangle(cornerRadius: 2).fill(swatch).frame(width: 8, height: 8) }
            Text(L(label)).foregroundStyle(Color.text2)
            Spacer(minLength: DS.sm)
            Text(L(value)).monospacedDigit().foregroundStyle(valueColor)
        }
        .font(DS.body)
        .accessibilityElement(children: .combine)
    }
}

struct IconButton: View {
    let systemName: String
    var help: String = ""
    let action: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(DS.body)
                .foregroundStyle(Color.text2)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: DS.rSmall, style: .continuous)
                    .fill(hover.value ? DS.raised : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(L(help))
        .onHover { hover.value = $0 }
    }
}

/// Texto pequeno de explicação ou aviso, que quebra em várias linhas.
@MainActor func note(_ text: String, color: Color = .text3) -> some View {
    Text(L(text)).font(DS.meta).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
}

/// Uma frase curta à vista e o resto ao passar o rato: os cartões não ficam com parágrafos que se repetem
/// sempre que se abre o separador.
@MainActor func note(_ text: String, more: String) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: DS.xs) {
        note(text)
        Image(systemName: "info.circle").font(DS.meta).foregroundStyle(Color.text3).accessibilityHidden(true)
    }
    .help(L(more))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(L(text))
    .accessibilityHint(L(more))
}

/// Ação discreta, em texto.
@MainActor func textLink(_ title: String, color: Color = .text2, action: @escaping () -> Void) -> some View {
    Button(L(title), action: action).buttonStyle(.plain).font(DS.meta).foregroundStyle(color).fixedSize()
}

// MARK: - Peças do redesenho (botões, mosaicos, seletores, "Copiado")

/// A regra dos botões do painel: uma pílula. `prominent` só para a ação principal de um cartão
/// (na cor de destaque); as outras ficam neutras. Os botões sem estilo próprio herdam esta,
/// porque o painel a aplica a todo o conteúdo.
struct PillButtonStyle: ButtonStyle {
    var prominent = false

    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, prominent: prominent)
    }

    private struct PillBody: View {
        let configuration: ButtonStyleConfiguration
        let prominent: Bool
        @Environment(\.isEnabled) private var isEnabled
        @StateObject private var hover = Box(false)

        var body: some View {
            let destructive = configuration.role == .destructive
            configuration.label
                .font(DS.body.weight(.medium))
                .lineLimit(1)
                .foregroundStyle(prominent ? AnyShapeStyle(Color.white)
                                 : destructive ? AnyShapeStyle(Color.attentionText) : AnyShapeStyle(Color.primary))
                .padding(.horizontal, 11).padding(.vertical, 4)
                .background(
                    Capsule(style: .continuous)
                        .fill(prominent ? AnyShapeStyle(.tint) : AnyShapeStyle(DS.raised))
                        .overlay(Capsule(style: .continuous).fill(Color.primary.opacity(
                            configuration.isPressed ? 0.12 : hover.value && isEnabled ? 0.05 : 0)))
                )
                .opacity(isEnabled ? 1 : 0.45)
                .contentShape(Capsule())
                .onHover { hover.value = $0 }
        }
    }
}

extension View {
    /// A ação principal de um cartão: pílula na cor de destaque.
    func prominentPill() -> some View { buttonStyle(PillButtonStyle(prominent: true)) }
}

/// Um ícone num quadrado arredondado com o nome por baixo (como no Centro de Controlo).
/// Usado nas secções das Ferramentas e nas ações da Captura.
struct IconTile: View {
    let title: String
    let symbol: String
    var tint: Color? = nil
    var selected = false
    let action: () -> Void
    @StateObject private var hover = Box(false)
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 15 * TextSize.current.scale, weight: .medium))
                    .foregroundStyle(selected ? Color.white : (tint ?? Color.primary.opacity(0.85)))
                    .frame(width: 36, height: 36)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(DS.raised))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.primary.opacity(hover.value && !selected && isEnabled ? 0.06 : 0))))
                    .shadow(color: selected ? Color.appAccent.opacity(0.35) : .clear, radius: 4, y: 1)
                Text(L(title))
                    .font(DS.meta.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? Color.primary : Color.text2)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 2)
            .opacity(isEnabled ? 1 : 0.45)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover.value = $0 }
        .accessibilityLabel(L(title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Seletor de duas ou três opções: a escolhida acende na cor de destaque, como a barra de separadores.
struct PillPicker<Value: Hashable>: View {
    let options: [(title: String, value: Value)]
    @Binding var selection: Value
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let on = option.value == selection
                Button { withAnimation(Motion.ease(0.15)) { selection = option.value } } label: {
                    Text(L(option.title))
                        .font(DS.body.weight(on ? .semibold : .medium))
                        .foregroundStyle(on ? Color.appAccent : Color.text2)
                        .frame(maxWidth: .infinity).frame(height: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(on ? Color.appAccent.opacity(scheme == .dark ? 0.22 : 0.14) : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .floatingTile(selected: false, accent: .appAccent, radius: 11)
    }
}

/// Um link "Copiar" que confirma: mostra "Copiado ✓" durante um segundo e meio.
struct CopyLink: View {
    var title = "Copiar"
    let action: () -> Void
    @StateObject private var done = Box(false)

    var body: some View {
        Button {
            action()
            flash(done)
        } label: {
            if done.value {
                Label(L("Copiado"), systemImage: "checkmark").foregroundStyle(Color.workingText)
            } else {
                Text(L(title)).foregroundStyle(Color.text2)
            }
        }
        .buttonStyle(.plain).font(DS.meta).fixedSize()
        .accessibilityLabel(L(done.value ? "Copiado" : title))
    }
}

/// O botão de ícone "Copiar", que passa a um visto durante um segundo e meio.
struct CopyIconButton: View {
    var help = "Copiar"
    let action: () -> Void
    @StateObject private var done = Box(false)

    var body: some View {
        IconButton(systemName: done.value ? "checkmark" : "doc.on.doc", help: done.value ? "Copiado" : help) {
            action()
            flash(done)
        }
        .foregroundStyle(done.value ? Color.workingText : Color.text2)
    }
}

/// Liga um estado durante um instante (a confirmação "Copiado").
@MainActor func flash(_ state: Box<Bool>, for seconds: Double = 1.5) {
    withAnimation(Motion.ease(0.15)) { state.value = true }
    Task { @MainActor in
        try? await Task.sleep(for: .seconds(seconds))
        withAnimation(Motion.ease(0.2)) { state.value = false }
    }
}
