import SwiftUI
import AppKit

struct CaptureView: View {
    @ObservedObject var store: CaptureStore
    @ObservedObject private var reading = ScreenToolsStore.shared
    @ObservedObject private var images = ImagesStore.shared
    @AppStorage("capture.copy") private var copyAfter = true
    @AppStorage("capture.microphone") private var microphone = false
    @AppStorage("capture.clicks") private var clicks = false
    @StateObject private var copiedColor = Box<String?>(nil)

    var body: some View {
        VStack(alignment: .leading, spacing: DS.md) {
            if store.needsPermission { permissionCard }
            captureCard
            readingCard
            QRMakerCard()
            if let error = store.error {
                Text(L(error)).font(DS.meta).foregroundStyle(Color.waitingText).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func closePanel() { AppState.controller?.closePanel() }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: DS.sm) {
            Text("Falta a permissão").font(DS.body.weight(.medium))
            note("Autoriza o AgentStats em Privacidade e Segurança → Gravação de ecrã e áudio do sistema (a lista de cima; a do mixer é outra). Depois fecha e volta a abrir o AgentStats.")
            Button("Abrir Definições do Sistema") {
                SystemSettings.open(.screenCapture)
            }
            .prominentPill()
        }
        .cardStyle()
    }

    /// Capturar e gravar no mesmo cartão: as cinco ações numa linha, as opções por baixo
    /// e a última captura no fim (antes eram três cartões).
    private var captureCard: some View {
        VStack(alignment: .leading, spacing: DS.md) {
            Text("Capturar").font(DS.body.weight(.medium))
            if store.isRecording {
                HStack(spacing: DS.sm) {
                    Image(systemName: "record.circle").foregroundStyle(Color.attentionText)
                    Text("A gravar o ecrã").font(DS.body)
                    Spacer()
                    Button("Parar e guardar", role: .destructive) { store.stop() }
                        .prominentPill()
                        .disabled(store.phase == .stopping)
                }
            } else {
                HStack(spacing: 0) {
                    ForEach(ShotKind.allCases, id: \.self) { kind in
                        IconTile(title: kind.title, symbol: kind.symbol) {
                            store.screenshot(kind, copy: copyAfter, willCapture: closePanel)
                        }
                    }
                    IconTile(title: "Gravar", symbol: "record.circle", tint: Palette.attention) {
                        store.record(microphone: microphone, clicks: clicks, willRecord: closePanel)
                    }
                    IconTile(title: "Gravar área", symbol: "rectangle.dashed.badge.record") {
                        // Gravar uma área fica com a ferramenta do macOS, que tem a seleção e o botão de parar.
                        closePanel()
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Screenshot.app"))
                    }
                }
                .disabled(store.phase != .idle)
                VStack(spacing: DS.xs) {
                    option("Copiar também para o clipboard", $copyAfter)
                    option("Gravar o microfone", $microphone)
                    option("Mostrar os cliques", $clicks)
                }
            }
            note("Guarda em Imagens e Filmes → AgentStats. Esc cancela.",
                 more: "As capturas vão para Imagens → AgentStats e as gravações do ecrã inteiro para Filmes → AgentStats. Para parar uma gravação, clica no AgentStats na barra de menus. Gravar área abre a ferramenta do macOS, que guarda onde estiver configurada.")
            if let last = store.last {
                Divider().opacity(0.5)
                lastRow(last)
            }
        }
        .cardStyle()
    }

    private var readingCard: some View {
        VStack(alignment: .leading, spacing: DS.sm) {
            Text("Ler o ecrã").font(DS.body.weight(.medium))
            HStack(spacing: 0) {
                IconTile(title: "Texto", symbol: "text.viewfinder") { closePanel(); Task { await reading.readText() } }
                IconTile(title: "Código QR", symbol: "qrcode.viewfinder") { closePanel(); Task { await reading.readCode() } }
                IconTile(title: "Cor", symbol: "eyedropper") { closePanel(); reading.pickColor() }
            }
            .disabled(reading.busy || store.phase != .idle)
            if let r = reading.result { readingResult(r) }
            note("O resultado vai para o clipboard. Tudo neste Mac, sem rede.")
        }
        .cardStyle()
    }

    @ViewBuilder private func readingResult(_ r: ScreenToolsStore.Result) -> some View {
        switch r {
        case .text(let t):
            VStack(alignment: .leading, spacing: DS.xs) {
                Text("Texto copiado").font(DS.meta).foregroundStyle(Color.text2)
                Text(L(t)).font(DS.meta).lineLimit(4).textSelection(.enabled)
            }
        case .codes(let codes):
            ForEach(codes, id: \.self) { c in
                HStack(spacing: DS.sm) {
                    Text(L(c)).font(DS.meta).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                    Spacer(minLength: DS.sm)
                    if let url = ScreenReading.webLink(c) {
                        textLink("Abrir") { NSWorkspace.shared.open(url) }.help(L(url.absoluteString))
                    }
                    CopyLink { reading.copy(c) }
                }
            }
        case .color(let hex, let rgb):
            HStack(spacing: DS.sm) {
                RoundedRectangle(cornerRadius: 4).fill(Color(hexString: hex)).frame(width: 20, height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.primary.opacity(0.2)))
                // Clicar num dos formatos copia-o e passa a ser o que a próxima cor copia (era um seletor à parte).
                colorValue(hex, format: "hex")
                colorValue(rgb, format: "rgb")
                Spacer(minLength: 0)
            }
        case .nothing(let why):
            note(why, color: .text2)
        }
    }

    private func colorValue(_ text: String, format: String) -> some View {
        let chosen = reading.colorFormat == format
        return Button {
            reading.colorFormat = format
            reading.copy(text)
            copiedColor.value = format
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                if copiedColor.value == format { withAnimation(Motion.ease(0.2)) { copiedColor.value = nil } }
            }
        } label: {
            HStack(spacing: 3) {
                Text(L(text)).font((chosen ? DS.body : DS.meta).monospaced())
                    .foregroundStyle(chosen ? Color.primary : Color.text2).lineLimit(1)
                if copiedColor.value == format {
                    Image(systemName: "checkmark").font(DS.meta.weight(.semibold)).foregroundStyle(Color.workingText)
                        .accessibilityLabel(L("Copiado"))
                }
            }
        }
        .buttonStyle(.plain)
        .help(chosen ? "Copiado. As próximas cores são copiadas neste formato." : "Copiar neste formato (e usá-lo nas próximas cores)")
    }

    private func lastRow(_ file: URL) -> some View {
        VStack(alignment: .leading, spacing: DS.xs) {
            HStack(spacing: 0) {
                // O nome do ficheiro (com a data por extenso) ficava cortado ao meio: mostra-se o tipo e quando.
                Image(systemName: file.pathExtension.lowercased() == "mov" ? "video" : "photo")
                    .font(DS.body).foregroundStyle(Color.text2).frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(file.pathExtension.lowercased() == "mov" ? "Última gravação" : "Última captura").font(DS.body)
                    Text(L(Self.when(file))).font(DS.meta).foregroundStyle(Color.text3)
                }
                .help(L(file.lastPathComponent))
                Spacer(minLength: DS.sm)
                IconButton(systemName: "eye", help: "Abrir") { NSWorkspace.shared.open(file) }
                if file.pathExtension == "png" {
                    CopyIconButton { store.copyLast() }
                }
                if file.pathExtension.lowercased() == "mov" {
                    if images.gifProgress != nil {
                        ProgressView().controlSize(.small).frame(width: 24)
                    } else {
                        IconButton(systemName: "photo.stack", help: "Converter em GIF") { Task { await images.makeGIF(from: file) } }
                    }
                }
                IconButton(systemName: "folder", help: "Mostrar no Finder") { Finder.reveal([file]) }
            }
            if let m = images.gifMessage {
                HStack {
                    note(m, color: .text2)
                    Spacer()
                    if let gif = images.lastGIF { textLink("Mostrar no Finder") { images.reveal([gif]) } }
                }
            }
        }
    }

    /// "hoje, 10:00", "ontem, 18:42" ou "12/12, 09:15".
    static func when(_ file: URL) -> String {
        let date = (try? file.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date()
        let time = Fmt.hm(date)
        let cal = Calendar.current
        if cal.isDateInToday(date) { return String(localized: "hoje, \(time)") }
        if cal.isDateInYesterday(date) { return String(localized: "ontem, \(time)") }
        return date.formatted(.dateTime.day().month(.abbreviated)) + ", " + time
    }

    // MARK: Peças

    private func option(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack(spacing: DS.sm) {
            Text(L(title)).font(DS.body)
            Spacer(minLength: DS.sm)
            Toggle(L(title), isOn: value).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }
    }

}
