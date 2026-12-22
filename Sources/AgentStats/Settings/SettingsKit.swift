import SwiftUI

// As peças das Definições, no estilo do painel: cartões grafite, linhas compactas, o controlo à direita.

/// Um grupo de linhas num cartão, com título pequeno por cima e uma nota opcional por baixo.
struct SettingsCard<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DS.sm) {
            if let title {
                Text(L(title).uppercased())
                    .font(.system(size: 10, weight: .semibold)).tracking(0.6)
                    .foregroundStyle(Color.text3)
                    .padding(.leading, DS.md)
            }
            VStack(alignment: .leading, spacing: 0) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .floatingTile(selected: false, accent: .appAccent)
            if let footer {
                Text(L(footer)).font(DS.meta).foregroundStyle(Color.text3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DS.md)
            }
        }
    }
}

/// Uma linha: nome (e explicação curta) à esquerda, o controlo à direita.
struct SettingRow<Control: View>: View {
    let title: String
    var subtitle: String? = nil
    var dimmed = false
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: DS.md) {
            VStack(alignment: .leading, spacing: 2) {
                Text(L(title)).font(.system(size: 13)).foregroundStyle(dimmed ? Color.text2 : Color.primary)
                if let subtitle {
                    Text(L(subtitle)).font(DS.meta).foregroundStyle(Color.text3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DS.md)
            control
        }
        .padding(.horizontal, DS.md)
        .padding(.vertical, subtitle == nil ? 9 : 8)
        .frame(minHeight: 36)
        .accessibilityElement(children: .contain)
    }
}

/// A linha fina entre linhas do mesmo cartão (encostada à esquerda do texto, como no macOS).
struct RowDivider: View {
    var body: some View {
        Rectangle().fill(DS.hairline).frame(height: 1).padding(.leading, DS.md)
    }
}

/// Linha com um interruptor.
struct ToggleRow: View {
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, subtitle: subtitle) {
            Toggle(L(title), isOn: $isOn).toggleStyle(.switch).controlSize(.small).labelsHidden()
        }
    }
}
