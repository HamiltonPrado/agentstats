import SwiftUI
import AppKit

enum ToolSection: String, CaseIterable, Identifiable {
    // A ordem é a da grelha: em cima o dia a dia, em baixo a manutenção do Mac.
    case windows, share, images, files, disks
    case cleanup, apps, startup, brew, ports
    var id: String { rawValue }
    var title: String {
        switch self {
        case .ports: "Rede"
        case .brew: "Homebrew"
        case .apps: "Desinstalar"
        case .cleanup: "Limpeza"
        case .disks: "Discos"
        case .startup: "Arranque"
        case .files: "Ficheiros"
        case .images: "Imagens"
        case .windows: "Janelas"
        case .share: "Partilhar"
        }
    }

    var symbol: String {
        switch self {
        case .windows: "macwindow.on.rectangle"
        case .share: "qrcode"
        case .images: "photo.on.rectangle"
        case .files: "doc.text.magnifyingglass"
        case .disks: "externaldrive"
        case .cleanup: "sparkles"
        case .apps: "xmark.app"
        case .startup: "power"
        case .brew: "mug"
        case .ports: "network"
        }
    }
}

struct ToolsView: View {
    /// Duas linhas de cinco ícones, todos do mesmo tamanho: em texto, os nomes compridos encolhiam.
    static let rows: [[ToolSection]] = stride(from: 0, to: ToolSection.allCases.count, by: 5).map {
        Array(ToolSection.allCases[$0..<min($0 + 5, ToolSection.allCases.count)])
    }

    @AppStorage(PrefKey.toolsSection) private var section: ToolSection = .ports

    var body: some View {
        VStack(alignment: .leading, spacing: DS.md) {
            QuickTogglesView(store: .shared)
            VStack(spacing: DS.md) {
                ForEach(Self.rows, id: \.self) { line in
                    HStack(spacing: 0) {
                        ForEach(line) { item in sectionButton(item) }
                    }
                }
            }
            .padding(.vertical, DS.md).padding(.horizontal, DS.xs)
            .floatingTile(selected: false, accent: .appAccent)

            switch section {
            case .ports:
                PortsView(store: .shared)
                DNSFlushView(store: .shared)
            case .brew: BrewView(store: .shared)
            case .apps: UninstallView(store: .shared)
            case .cleanup:
                CleaningModeCard(store: .shared)
                CleanupView(store: .shared)
            case .disks: DisksView(store: .shared)
            case .startup: StartupView(store: .shared)
            case .files: LargeFilesView(store: .shared)
            case .images: ImagesView(store: .shared)
            case .windows: WindowsView()
            case .share: ShareView(store: .shared)
            }
        }
    }

    private func sectionButton(_ item: ToolSection) -> some View {
        IconTile(title: item.title, symbol: item.symbol, selected: section == item) {
            withAnimation(Motion.ease(0.15)) { section = item }
        }
    }
}
