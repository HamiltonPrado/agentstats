import SwiftUI
import AppKit

struct BrewView: View {
    @ObservedObject var store: BrewStore
    @StateObject private var showDependencies = Box(false)

    /// Os nomes dos pacotes, fora da frase traduzida (uma interpolação dentro de outra estragava a chave).
    static func names(_ packages: [BrewPackage]) -> String { packages.map(\.name).joined(separator: ", ") }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.sm) {
            if store.brew == nil && !store.loaded {
                Text("Homebrew").font(DS.body.weight(.medium))
                note("O Homebrew não está instalado neste Mac.")
            } else {
                content
            }
        }
        .cardStyle()
        .task { if !store.busy { await store.refresh() } }
    }

    @ViewBuilder private var content: some View {
        HStack(spacing: DS.sm) {
            Text(L(title)).font(DS.body.weight(.medium)).lineLimit(1)
            Spacer(minLength: DS.sm)
            // A ação principal no cabeçalho, como botão; procurar fica num ícone ao lado.
            if store.outdated.count > 1, store.running == nil, store.confirming != .upgradeAll {
                Button(String(localized: "Atualizar os \(store.outdated.count)")) { store.confirming = .upgradeAll }
                    .prominentPill()
            }
            IconButton(systemName: "arrow.clockwise", help: "Procurar atualizações") { Task { await store.perform(.updateIndex) } }
                .disabled(store.busy)
        }
        if let running = store.running {
            HStack(spacing: DS.sm) {
                Image(systemName: "hourglass").font(DS.meta).foregroundStyle(Color.text2)
                Text(L(progress(running))).font(DS.meta).foregroundStyle(Color.text2)
            }
        } else if store.outdated.count > 1 {
            if store.confirming == .upgradeAll {
                ConfirmBar(text: String(localized: "Atualizar \(store.outdated.count) pacotes? (\(BrewView.names(store.outdated))) O Homebrew pode atualizar também as dependências."),
                           confirm: "Atualizar", cancel: { store.confirming = nil },
                           action: { Task { await store.perform(.upgradeAll) } })
            }
        }
        if let message = store.message { note(message, color: .text2) }
        if let output = store.output, !output.isEmpty {
            Text(L(output))
                .font(.system(size: 10 * TextSize.current.scale, design: .monospaced))
                .foregroundStyle(Color.text2).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(DS.sm)
                .background(RoundedRectangle(cornerRadius: DS.rSmall, style: .continuous).fill(DS.raised))
        }
        if !store.loaded { note("A ler a lista do Homebrew…") }

        let visible = store.packages.filter { showDependencies.value || $0.requested || $0.outdated }
        ForEach(visible) { package in row(package) }

        let hidden = store.packages.count - store.packages.filter { $0.requested || $0.outdated }.count
        if hidden > 0 {
            textLink(showDependencies.value ? "Esconder dependências" : String(localized: "Mostrar \(hidden) dependências")) { showDependencies.value.toggle() }
        }
        note("Remover não leva dependências nem os dados das apps. O que precisar de password de administrador falha: corre-o no Terminal.")
    }

    private var title: String {
        guard store.loaded else { return "Homebrew" }
        let count = store.outdated.count
        return count == 0 ? "Tudo atualizado" : String(localized: "\(count) por atualizar")
    }

    private func progress(_ action: BrewAction) -> String {
        switch action {
        case .updateIndex: "A procurar atualizações…"
        case .upgrade(let p): String(localized: "A atualizar \(p.name)…")
        case .upgradeAll: "A atualizar tudo…"
        case .uninstall(let p): String(localized: "A remover \(p.name)…")
        }
    }

    @ViewBuilder private func row(_ package: BrewPackage) -> some View {
        VStack(alignment: .leading, spacing: DS.xs) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(L(package.name)).font(DS.body).lineLimit(1)
                    Text(L(detail(package))).font(DS.meta.monospacedDigit()).lineLimit(1).truncationMode(.middle)
                        .foregroundStyle(package.outdated && !package.pinned ? AnyShapeStyle(Color.waitingText) : AnyShapeStyle(Color.text3))
                }
                Spacer(minLength: DS.sm)
                if package.outdated && !package.pinned {
                    IconButton(systemName: "arrow.up.circle", help: String(localized: "Atualizar \(package.name)…")) { store.confirming = .upgrade(package) }
                }
                IconButton(systemName: "trash", help: String(localized: "Remover \(package.name)…")) { store.confirming = .uninstall(package) }
            }
            .disabled(store.busy)
            if store.confirming == .upgrade(package) {
                ConfirmBar(text: String(localized: "Atualizar \(package.name) para \(package.latest)? O Homebrew pode atualizar também as dependências."),
                           confirm: "Atualizar", cancel: { store.confirming = nil },
                           action: { Task { await store.perform(.upgrade(package)) } })
            } else if store.confirming == .uninstall(package) {
                ConfirmBar(text: String(localized: "Remover \(package.name) com o Homebrew? Não vai para o Lixo."),
                           confirm: "Remover", cancel: { store.confirming = nil },
                           action: { Task { await store.perform(.uninstall(package)) } })
            }
        }
        .padding(.vertical, DS.xs)
    }

    private func detail(_ package: BrewPackage) -> String {
        var parts = [package.outdated ? "\(package.installed) → \(package.latest)" : package.installed]
        if package.kind == .cask { parts.append("app") }
        if package.pinned { parts.append("fixado") }
        return parts.joined(separator: " · ")
    }
}
