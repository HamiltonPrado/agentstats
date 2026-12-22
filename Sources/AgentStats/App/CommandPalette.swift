import SwiftUI

/// Um comando da paleta (⌘K): ir para um separador ou uma ferramenta, ou fazer uma ação logo.
struct PaletteCommand: Identifiable {
    enum Kind { case place, action }
    let id: String
    let title: String
    var group: String
    let symbol: String
    /// Palavras que também o encontram (em português e em inglês, sem acentos).
    var keywords: String = ""
    var kind: Kind = .action
    /// À direita da linha: o estado de uma sessão, ou o que o Enter faz.
    var detail: String? = nil
    /// Texto do utilizador (sessões, clipboard): mostra-se tal como é, nunca se traduz.
    var verbatim = false
    let run: @MainActor () -> Void

    var display: String { verbatim ? title : L(title) }
}

/// A pesquisa: sem distinguir maiúsculas nem acentos, o início das palavras conta mais.
enum PaletteMatch {
    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// nil quando não corresponde; quanto maior, melhor. Todas as palavras da pesquisa têm de aparecer.
    static func score(title: String, keywords: String, query: String) -> Int? {
        let words = fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return 0 }
        let t = fold(title), k = fold(keywords)
        var total = 0
        for w in words {
            if t.hasPrefix(w) { total += 30 }
            else if t.contains(" " + w) { total += 20 }
            else if t.contains(w) { total += 10 }
            else if k.contains(w) { total += 5 }
            else { return nil }
        }
        return total
    }

    static func filter(_ commands: [PaletteCommand], query: String) -> [PaletteCommand] {
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty else { return commands }
        let ranked = commands.enumerated()
            .compactMap { i, c in score(title: c.display, keywords: c.keywords + " " + c.title, query: query).map { (c, $0, i) } }
            .sorted { ($0.1, -$0.2) > ($1.1, -$1.2) }
            .map(\.0)
        // Cada grupo junto e uma só vez, pela ordem do seu melhor resultado; o conteúdo não enche a lista.
        var order: [String] = []
        var groups: [String: [PaletteCommand]] = [:]
        for c in ranked {
            if groups[c.group] == nil { order.append(c.group) }
            if c.verbatim && (groups[c.group]?.count ?? 0) >= maxContentPerGroup { continue }
            groups[c.group, default: []].append(c)
        }
        return order.flatMap { groups[$0] ?? [] }
    }

    static let maxContentPerGroup = 8
}

/// Os comandos disponíveis. `go` muda de separador no painel; `close` fecha o painel antes de uma ação
/// que mexe noutra app (janelas, capturas, ler o ecrã).
@MainActor
enum PaletteCatalog {
    static func all(go: @escaping (Tab) -> Void, close: @escaping () -> Void) -> [PaletteCommand] {
        var out: [PaletteCommand] = []
        let places = L("Ir para")
        for tab in TabLayout.currentVisible {
            out.append(.init(id: "tab.\(tab.rawValue)", title: tab.title, group: places, symbol: tab.icon,
                             keywords: tab.rawValue, kind: .place) { go(tab) })
        }
        let tools = L("Ferramentas")
        for section in ToolSection.allCases {
            out.append(.init(id: "tool.\(section.rawValue)", title: section.title, group: tools, symbol: section.symbol,
                             keywords: "ferramentas tools " + section.rawValue, kind: .place) {
                Pref.set(section.rawValue, PrefKey.toolsSection)
                go(.tools)
            })
        }

        let actions = L("Ações")
        func action(_ id: String, _ title: String, _ symbol: String, _ keywords: String, closing: Bool = false,
                    _ run: @escaping @MainActor () -> Void) {
            out.append(.init(id: id, title: title, group: actions, symbol: symbol, keywords: keywords) {
                if closing { close() }
                run()
            })
        }
        action("timer.pomodoro", "Começar um Pomodoro", "timer", "foco focus pomodoro") { TimerStore.shared.startPomodoro() }
        for minutes in [5.0, 10, 25] {
            action("timer.\(Int(minutes))", String(localized: "Temporizador de \(Int(minutes)) min"), "timer", "timer temporizador") {
                TimerStore.shared.startTimer(minutes: minutes)
            }
        }
        if TimerStore.shared.plan != nil {
            action("timer.stop", "Parar o temporizador", "stop.circle", "timer stop parar") { TimerStore.shared.stop() }
        }
        for kind in ShotKind.allCases {
            action("shot.\(kind)", String(localized: "Captura: \(L(kind.title))"), kind.symbol, "screenshot captura ecra", closing: true) {
                _ = CaptureStore.shared.screenshot(kind, copy: Pref.bool("capture.copy", true))
            }
        }
        action("read.text", "Copiar texto do ecrã", "text.viewfinder", "ocr ler texto read text", closing: true) {
            Task { await ScreenToolsStore.shared.readText() }
        }
        action("read.qr", "Ler um código QR", "qrcode.viewfinder", "qr code ler read", closing: true) {
            Task { await ScreenToolsStore.shared.readCode() }
        }
        action("pick.color", "Apanhar uma cor do ecrã", "eyedropper", "cor color picker hex rgb", closing: true) {
            ScreenToolsStore.shared.pickColor()
        }
        action("mic", MicMuteStore.shared.muted ? "Voltar a ligar o microfone" : "Silenciar o microfone",
               MicMuteStore.shared.muted ? "mic" : "mic.slash", "mic microfone mute silenciar") { MicMuteStore.shared.toggle() }
        action("presentation", PresentationMode.shared.active ? "Desligar o modo apresentação" : "Ligar o modo apresentação",
               "play.rectangle", "apresentar present apresentacao") { Task { await PresentationMode.shared.toggle() } }
        action("dark", "Mudar o modo escuro", "moon", "dark escuro tema") { Task { await QuickTogglesStore.shared.toggleDarkMode() } }
        action("icons", "Mostrar ou esconder os ícones da secretária", "eye", "icones desktop secretaria") {
            Task { await QuickTogglesStore.shared.toggleDesktopIcons() }
        }

        let windows = L("Janelas")
        for w in WindowAction.allCases {
            out.append(.init(id: "window.\(w.rawValue)", title: w.title, group: windows, symbol: "macwindow",
                             keywords: "janela window " + w.rawValue) {
                close()
                WindowMover.apply(w)
            })
        }

        out.append(.init(id: "settings", title: "Definições", group: actions, symbol: "gearshape", keywords: "settings preferencias") {
            AppState.controller?.openSettings()
        })
        return out
    }
}

/// O conteúdo que também se encontra: sessões, snippets e histórico do clipboard.
/// Só aparece ao escrever: abrir o ⌘K nunca mostra o que copiaste.
extension PaletteCatalog {
    static func content(sessions: [AgentSession], clipboard: ClipboardStore) -> [PaletteCommand] {
        var out: [PaletteCommand] = sessions.map { s in
            PaletteCommand(id: "session.\(s.id)", title: s.title, group: L("Sessões"), symbol: s.state.icon,
                           keywords: "\(s.project) \(s.kind)", kind: .place, detail: L(s.state.label), verbatim: true) {
                AppState.controller?.open(s)
            }
        }
        // Sem Acessibilidade só se copia: diz-se antes, para o Enter não surpreender.
        let does = L(AXIsProcessTrusted() ? "Colar" : "Copiar")
        out += clipboard.snippets.map { s in
            PaletteCommand(id: "snippet.\(s.id)", title: s.name.isEmpty ? ClipboardRules.preview(s.text) : s.name, group: L("Snippets"),
                           symbol: "text.quote", keywords: String(s.text.prefix(searchedLength)), detail: does, verbatim: true) {
                QuickPaste.paste(s.text, store: clipboard)
            }
        }
        // Com o histórico desligado o separador esconde-o: aqui também.
        out += (clipboard.enabled ? clipboard.items : []).filter { $0.image == nil }.map { i in
            PaletteCommand(id: "clip.\(i.id)", title: ClipboardRules.preview(i.text), group: L("Clipboard"),
                           symbol: i.pinned ? "pin.fill" : "doc.on.clipboard", keywords: String(i.text.prefix(searchedLength)),
                           detail: does, verbatim: true) {
                QuickPaste.paste(i, store: clipboard)
            }
        }
        return out
    }

    /// Até onde se procura em cada texto: um item pode ter 50 KB e a pesquisa corre a cada tecla.
    private static let searchedLength = 2_000
}

/// A paleta: um campo de pesquisa e a lista. ↑↓ escolhem, Enter faz, Esc fecha.
struct CommandPalette: View {
    let commands: [PaletteCommand]
    var content: [PaletteCommand] = []
    /// Só para as capturas: abre já com esta pesquisa.
    var initialQuery = ""
    let dismiss: () -> Void
    @StateObject private var query = Box("")
    @StateObject private var selected = Box(0)
    @FocusState private var focused: Bool

    private var results: [PaletteCommand] {
        let empty = query.value.trimmingCharacters(in: .whitespaces).isEmpty
        return PaletteMatch.filter(empty ? commands : commands + content, query: query.value)
    }

    var body: some View {
        let list = results
        VStack(spacing: 0) {
            HStack(spacing: DS.sm) {
                Image(systemName: "magnifyingglass").foregroundStyle(Color.text2)
                TextField(L("Procurar ações, sessões, clipboard…"), text: $query.value)
                    .textFieldStyle(.plain).font(.system(size: 14 * TextSize.current.scale))
                    .focused($focused)
                    .onSubmit { run(list) }
                    .onKeyPress(.downArrow) { move(1, in: list); return .handled }
                    .onKeyPress(.upArrow) { move(-1, in: list); return .handled }
                    .onKeyPress(.escape) { dismiss(); return .handled }
                    .onChange(of: query.value) { _, _ in selected.value = 0 }
                Text("esc").font(DS.meta).foregroundStyle(Color.text3)
                    .padding(.horizontal, 5).padding(.vertical, 1)
                    .background(RoundedRectangle(cornerRadius: 4).strokeBorder(DS.hairline))
                    .accessibilityHidden(true)
            }
            .padding(DS.md)
            Divider().opacity(0.6)
            if list.isEmpty {
                Text("Nada encontrado").font(DS.body).foregroundStyle(Color.text3)
                    .frame(maxWidth: .infinity).padding(.vertical, DS.lg)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, c in
                                if i == 0 || list[i - 1].group != c.group {
                                    Text(c.group.uppercased())
                                        .font(.system(size: 10 * TextSize.current.scale, weight: .semibold)).tracking(0.5)
                                        .foregroundStyle(Color.text3)
                                        .padding(.horizontal, DS.sm).padding(.top, i == 0 ? 0 : DS.sm).padding(.bottom, 2)
                                }
                                row(c, highlighted: i == min(selected.value, list.count - 1)) { selected.value = i; run(list) }
                                    .id(c.id)
                            }
                        }
                        .padding(DS.sm)
                    }
                    .scrollIndicators(.never)
                    .onChange(of: selected.value) { _, i in
                        if list.indices.contains(i) { proxy.scrollTo(list[i].id) }
                    }
                }
            }
        }
        .frame(height: 360)
        .onAppear {
            if !initialQuery.isEmpty { query.value = initialQuery }
            focused = true
        }
    }

    private func row(_ c: PaletteCommand, highlighted: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.sm) {
                Image(systemName: c.symbol).font(DS.body).frame(width: 18)
                    .foregroundStyle(highlighted ? Color.white : Color.text2)
                Text(c.display).font(DS.body).lineLimit(1)
                    .foregroundStyle(highlighted ? Color.white : Color.primary)
                Spacer(minLength: DS.sm)
                if let detail = c.detail {
                    Text(detail).font(DS.meta).lineLimit(1).fixedSize()
                        .foregroundStyle(highlighted ? Color.white.opacity(0.85) : Color.text3)
                }
                if highlighted {
                    Image(systemName: c.kind == .place ? "arrow.right" : "return").font(DS.meta).foregroundStyle(.white.opacity(0.8))
                }
            }
            .padding(.horizontal, DS.sm).frame(height: 28)
            .background(RoundedRectangle(cornerRadius: DS.rSmall, style: .continuous)
                .fill(highlighted ? Color.appAccent : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([c.display, c.detail].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(highlighted ? .isSelected : [])
    }

    private func move(_ by: Int, in list: [PaletteCommand]) {
        guard !list.isEmpty else { return }
        selected.value = (min(selected.value, list.count - 1) + by + list.count) % list.count
    }

    private func run(_ list: [PaletteCommand]) {
        guard !list.isEmpty else { return }
        let c = list[min(selected.value, list.count - 1)]
        dismiss()
        c.run()
    }
}
