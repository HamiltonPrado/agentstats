import AppKit

/// Estilo do texto na barra de menus (Definições → Barra de menus).
enum MenuBarStyle: String, CaseIterable, Identifiable {
    case labeled, compact, graphs
    static let defaultsKey = "bar.style"
    var id: String { rawValue }
    var title: String {
        switch self { case .labeled: "Com rótulos"; case .compact: "Compacto"; case .graphs: "Mini-gráficos" }
    }
    static var current: MenuBarStyle {
        MenuBarStyle(rawValue: UserDefaults.standard.string(forKey: defaultsKey) ?? "") ?? .labeled
    }
}

/// Desenha o conteúdo da barra de menus diretamente com AppKit/CoreText.
/// (Muito mais barato do que renderizar uma vista SwiftUI a cada atualização.)
@MainActor
enum MenuBarDrawer {
    /// A altura útil da barra de menus: dá para duas linhas legíveis com ar entre elas.
    private static let height: CGFloat = 22
    private static let spacing: CGFloat = 10
    private static let graphWidth: CGFloat = 22
    private static let defaultMetricOrder = MenuBarMetric.allCases.map(\.rawValue)

    static var metricOrderKey: String { "bar.order" }
    static let colorDotKey = "bar.colorDot"

    /// Cor de um elemento: `nil` = cor do texto da barra (modelo); senão, uma cor de estado.
    private typealias Tint = NSColor?

    private enum Segment {
        case symbol(String, CGFloat, Tint)
        case text(String, NSFont)
        case cell(title: String, value: String)
        case value(String)                                   // estilo compacto: só o número
        case graph(title: String, value: String, values: [Double], max: Double)
        case net(up: String, down: String)
    }

    private static let titleFont = NSFont.systemFont(ofSize: 8, weight: .semibold)
    private static let valueFont = rounded(12, .semibold)
    private static let compactFont = rounded(13, .medium)
    private static let agentFont = rounded(12, .semibold)
    private static let netFont = rounded(9.5, .semibold)
    private static let unitFont = rounded(8.5, .medium)
    /// Os rótulos (CPU, RAM…) e as setas da rede ficam mais claros que os números: lê-se primeiro o valor.
    /// Na imagem-modelo o macOS respeita a transparência, em claro e em escuro.
    private static let dim: CGFloat = 0.65

    /// SF arredondada com algarismos de largura fixa: os números mudam sem a barra tremer.
    private static func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        guard let d = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: d, size: size) ?? base
    }

    /// A largura reservada a cada valor: dois algarismos, o normal, para a barra não mudar de tamanho a cada
    /// amostra. Reservar sempre "100%" deixava vazios desiguais; quando lá chega, a métrica alarga.
    private static func reserved(_ value: String) -> String {
        if value.hasSuffix("%") { return value.count > 3 ? "100%" : "88%" }
        if value.hasSuffix("°") { return value.count > 3 ? "100°" : "88°" }
        if value.hasSuffix("/s") { return "↓88,8\u{2009}MB/s" }
        return value
    }

    private static func segments(_ m: Monitor, style: MenuBarStyle, colored: Bool) -> [Segment] {
        var s: [Segment] = []
        let agents = MenuBarMetric.agents.isOn, cpu = MenuBarMetric.cpu.isOn, ram = MenuBarMetric.ram.isOn
        let gpu = MenuBarMetric.gpu.isOn, temp = MenuBarMetric.temp.isOn, net = MenuBarMetric.net.isOn
        let bat = MenuBarMetric.battery.isOn

        if !m.activeAlerts.isEmpty { s.append(.symbol("exclamationmark.triangle.fill", 11, colored ? .systemOrange : nil)) }
        if m.needsAttentionCount > 0 {
            s.append(.symbol("hand.raised.fill", 11, colored ? .systemRed : nil))
            // Com mais de um à espera, o número: só a mão não dizia quantos.
            if m.needsAttentionCount > 1 { s.append(.text("\(m.needsAttentionCount)", agentFont)) }
        }
        let storedOrder = UserDefaults.standard.string(forKey: metricOrderKey)?
            .split(separator: ",").map(String.init) ?? []
        var seen = Set<String>()
        let order = storedOrder.filter { defaultMetricOrder.contains($0) && seen.insert($0).inserted }
            + defaultMetricOrder.filter { seen.insert($0).inserted }

        /// Uma métrica no estilo escolhido.
        func metric(_ title: String, _ value: String, history: [Double]? = nil, max: Double = 1) -> Segment {
            switch style {
            case .labeled: return .cell(title: title, value: value)
            case .compact: return .value(value)
            case .graphs:
                if let history, history.count > 1 { return .graph(title: title, value: value, values: history, max: max) }
                return .cell(title: title, value: value)
            }
        }

        for item in order {
            switch item {
            case "agents" where agents:
                // O ponto de estado: cheio a trabalhar, vazio sem nada. A cores: verde a trabalhar, vermelho precisa de ti.
                let dotColor: Tint = !colored ? nil
                    : m.needsAttentionCount > 0 ? .systemRed
                    : m.workingCount > 0 ? .systemGreen
                    : nil
                s.append(.symbol(m.workingCount > 0 || m.needsAttentionCount > 0 ? "circle.fill" : "circle", 7, dotColor))
                s.append(.text("\(m.workingCount)/\(m.liveAgentCount)", agentFont))
            case "cpu" where cpu:
                s.append(metric("CPU", Fmt.pct(m.bar.cpu), history: m.cpuHistory.values))
            case "ram" where ram:
                s.append(metric("RAM", Fmt.pct(m.bar.ram), history: m.memHistory.values))
            case "gpu" where gpu:
                if let g = m.bar.gpu { s.append(metric("GPU", Fmt.pct(g), history: m.gpuHistory.values)) }
            case "temp" where temp:
                if let t = m.bar.temp { s.append(metric("TEMP", String(format: "%.0f°", t), history: m.tempHistory.values, max: 110)) }
            case "net" where net:
                let up = Fmt.rate(m.bar.up, short: true), down = Fmt.rate(m.bar.down, short: true)
                switch style {
                case .compact: s.append(.value("↓" + down))
                case .graphs:
                    let mx = Swift.max((m.downHistory.values + m.upHistory.values).max() ?? 1, 10_000)
                    s.append(.graph(title: L("REDE"), value: "↓" + down, values: m.downHistory.values, max: mx))
                case .labeled: s.append(.net(up: up, down: down))
                }
            case "battery" where bat:
                if let b = m.battery { s.append(metric(L(b.isCharging ? "CARGA" : "BAT"), Fmt.pct(b.percent))) }
            case "limits" where MenuBarMetric.limits.isOn:
                // Por plano, só a janela mais gasta, com o nome dela: "CLAUDE 5H 42%".
                for limits in m.planLimits {
                    guard let w = limits.tightest else { continue }
                    let value = Fmt.pct(w.usedPercent / 100)
                    if style == .compact {
                        s.append(.value([w.shortLabel.lowercased(), value].filter { !$0.isEmpty }.joined(separator: " ")))
                    } else {
                        s.append(.cell(title: [limits.provider.rawValue.uppercased(), w.shortLabel].filter { !$0.isEmpty }.joined(separator: " "), value: value))
                    }
                }
            default:
                break
            }
        }
        if s.isEmpty { s.append(.symbol("gauge.with.dots.needle.33percent", 12, nil)) }
        return s
    }

    private static func attr(_ str: String, _ font: NSFont, _ color: NSColor, kern: CGFloat = 0) -> NSAttributedString {
        NSAttributedString(string: str, attributes: [.font: font, .foregroundColor: color, .kern: kern])
    }

    /// Desenha com a linha de base em `baseline`: alinha-se pelas letras e não pela caixa da fonte, que tem folgas.
    private static func draw(_ str: String, _ font: NSFont, _ color: NSColor, x: CGFloat, baseline: CGFloat, kern: CGFloat = 0) {
        attr(str, font, color, kern: kern).draw(at: NSPoint(x: x, y: baseline - font.ascender))
    }

    private static func textWidth(_ str: String, _ font: NSFont, kern: CGFloat = 0) -> CGFloat {
        // O kern também vai depois da última letra: não conta para centrar.
        attr(str, font, .black, kern: kern).size().width - kern
    }

    /// A linha de base que centra uma só linha de texto na barra.
    private static func centered(_ font: NSFont) -> CGFloat { (height + font.capHeight) / 2 }

    /// As linhas de base de duas linhas, com `gap` entre elas e o conjunto centrado na barra.
    private static func baselines(_ top: NSFont, _ bottom: NSFont, gap: CGFloat) -> (CGFloat, CGFloat) {
        let first = (height - top.capHeight - gap - bottom.capHeight) / 2 + top.capHeight
        return (first, first + gap + bottom.capHeight)
    }

    private static let titleKern: CGFloat = 0.3

    private static func cellWidth(_ t: String, _ v: String) -> CGFloat {
        ceil(max(textWidth(t, titleFont, kern: titleKern), textWidth(reserved(v), valueFont), textWidth(v, valueFont)))
    }

    /// Rótulo em cima, valor em baixo, os dois centrados na largura reservada.
    private static func drawCell(_ t: String, _ v: String, x: CGFloat, width w: CGFloat, ink: NSColor) {
        let (top, bottom) = baselines(titleFont, valueFont, gap: 3)
        draw(t, titleFont, ink.withAlphaComponent(dim), x: x + (w - textWidth(t, titleFont, kern: titleKern)) / 2, baseline: top, kern: titleKern)
        draw(v, valueFont, ink, x: x + (w - textWidth(v, valueFont)) / 2, baseline: bottom)
    }

    /// A rede em três colunas: seta, número encostado à direita e unidade. Assim "42,0 KB/s" e "6,1 MB/s"
    /// ficam alinhados entre si, e a largura não muda com os números.
    private static let netColumns: (arrow: CGFloat, number: CGFloat, unit: CGFloat) = (
        ceil(max(textWidth("↑", netFont), textWidth("↓", netFont))) + 3,
        ceil(max(textWidth("88,8", netFont), textWidth("888", netFont))),
        ceil(["KB/s", "MB/s", "GB/s"].map { textWidth($0, unitFont) }.max() ?? 0) + 2)

    private static func drawNet(up: String, down: String, x: CGFloat, ink: NSColor) {
        let (top, bottom) = baselines(netFont, netFont, gap: 4)
        let soft = ink.withAlphaComponent(dim)
        for (arrow, rate, base) in [("↑", up, top), ("↓", down, bottom)] {
            let parts = rate.split(whereSeparator: \.isWhitespace).map(String.init)
            let number = parts.first ?? "", unit = parts.count > 1 ? parts[1] : ""
            let edge = x + netColumns.arrow + netColumns.number
            draw(arrow, netFont, soft, x: x, baseline: base)
            draw(number, netFont, ink, x: edge - textWidth(number, netFont), baseline: base)
            draw(unit, unitFont, soft, x: edge + 2, baseline: base)
        }
    }

    private static func symbolImage(_ name: String, _ size: CGFloat) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .semibold))
    }

    private static func width(_ seg: Segment) -> CGFloat {
        let c = NSColor.black
        switch seg {
        case .symbol(let n, let size, _): return ceil(symbolImage(n, size)?.size.width ?? size)
        case .text(let t, let f): return ceil(attr(t, f, c).size().width)
        case .cell(let t, let v): return cellWidth(t, v)
        case .value(let v): return ceil(max(textWidth(reserved(v), compactFont), textWidth(v, compactFont)))
        case .graph(let t, let v, _, _): return cellWidth(t, v) + 4 + graphWidth
        case .net: return netColumns.arrow + netColumns.number + netColumns.unit
        }
    }

    /// Desenha o ícone da barra de menus.
    /// - Sem cores: imagem-modelo (o macOS pinta-a com a cor da barra, em claro e escuro).
    /// - Com o ponto a cores: imagem normal, com o texto na cor da barra (`appearance`) e o ponto colorido.
    static func image(_ m: Monitor, appearance: NSAppearance? = nil, recording: String? = nil, timer: String? = nil,
                      micMuted: Bool = false, meeting: String? = nil, presenting: Bool = false) -> NSImage {
        let colored = Pref.bool(colorDotKey, false) || recording != nil || micMuted
        let style = MenuBarStyle.current
        // A gravar, a barra mostra só isso (sempre a vermelho): não pode passar despercebido.
        // Com o temporizador a correr, o tempo vem antes das métricas.
        // Microfone silenciado: sempre visível, a vermelho, para não se esquecer.
        let micSegs: [Segment] = micMuted ? [.symbol("mic.slash.fill", 12, .systemRed)] : []
        let meetingSegs: [Segment] = meeting.map { [.symbol("calendar", 12, nil), .text($0, agentFont)] } ?? []
        let presentingSegs: [Segment] = presenting ? [.symbol("play.rectangle.fill", 12, nil)] : []
        let timerSegs: [Segment] = presentingSegs + micSegs + meetingSegs + (timer.map { [.symbol("timer", 12, nil), .text($0, agentFont)] } ?? [])
        let segs: [Segment] = recording.map { [.symbol("stop.circle.fill", 13, .systemRed), .text($0, agentFont)] }
            ?? (timerSegs + segments(m, style: style, colored: colored))
        // símbolo + texto dos agentes ficam juntos (3 pt); o resto separado por `spacing`
        let widths = segs.map(width)
        var gaps: [CGFloat] = []
        for i in segs.indices.dropLast() {
            if case .symbol(let n, _, _) = segs[i], n.hasPrefix("circle"), case .text = segs[i + 1] { gaps.append(3) }
            else { gaps.append(spacing) }
        }
        let total = widths.reduce(0, +) + gaps.reduce(0, +) + 2

        // Rasteriza uma única vez para um bitmap (um NSImage com drawingHandler seria redesenhado
        // pela barra de menus a cada atualização visual).
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(total * scale)), pixelsHigh: Int(height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let bctx = NSGraphicsContext(bitmapImageRep: rep) else { return NSImage() }
        rep.size = NSSize(width: total, height: height)

        let draw = {
            // Cor do texto: preto na imagem-modelo; a cor do texto da barra na imagem a cores.
            let ink: NSColor = colored ? NSColor.labelColor.usingColorSpace(.deviceRGB) ?? .labelColor : .black
            NSGraphicsContext.saveGraphicsState()
            let cg = bctx.cgContext
            cg.scaleBy(x: scale, y: scale)
            cg.translateBy(x: 0, y: height)
            cg.scaleBy(x: 1, y: -1)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)
            var x: CGFloat = 1
            for (i, seg) in segs.enumerated() {
                let w = widths[i]
                switch seg {
                case .symbol(let n, let size, let tint):
                    if let sym = symbolImage(n, size) {
                        let sz = sym.size
                        let rect = NSRect(x: x, y: (height - sz.height) / 2, width: sz.width, height: sz.height)
                        let color = tint ?? ink
                        // pinta o símbolo com a cor pedida (o símbolo é uma máscara)
                        let tinted = NSImage(size: sz, flipped: false) { r in
                            sym.draw(in: r)
                            color.set()
                            r.fill(using: .sourceAtop)
                            return true
                        }
                        tinted.draw(in: rect)
                    }
                case .text(let t, let f):
                    Self.draw(t, f, ink, x: x, baseline: centered(f))
                case .cell(let t, let v):
                    drawCell(t, v, x: x, width: w, ink: ink)
                case .value(let v):
                    Self.draw(v, compactFont, ink, x: x, baseline: centered(compactFont))
                case .graph(let t, let v, let values, let mx):
                    drawCell(t, v, x: x, width: w - 4 - graphWidth, ink: ink)
                    let gx = x + w - graphWidth
                    drawSparkline(values.suffix(30), in: NSRect(x: gx, y: 4, width: graphWidth, height: 14), max: mx, color: ink)
                case .net(let up, let down): drawNet(up: up, down: down, x: x, ink: ink)
                }
                x += w + (i < gaps.count ? gaps[i] : 0)
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        // As cores do sistema (labelColor) resolvem-se com a aparência da barra de menus
        if colored, let appearance { appearance.performAsCurrentDrawingAppearance(draw) } else { draw() }

        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        img.isTemplate = !colored
        return img
    }

    /// Mini-gráfico: área suave com a linha por cima (coordenadas viradas: y cresce para baixo).
    private static func drawSparkline(_ values: ArraySlice<Double>, in r: NSRect, max mx: Double, color: NSColor) {
        let vals = Array(values)
        guard vals.count > 1 else { return }
        let top = Swift.max(mx, 0.0001)
        let pts = vals.enumerated().map { i, v in
            NSPoint(x: r.minX + r.width * CGFloat(i) / CGFloat(vals.count - 1),
                    y: r.maxY - r.height * CGFloat(Swift.min(v / top, 1)))
        }
        let area = NSBezierPath()
        area.move(to: NSPoint(x: pts[0].x, y: r.maxY))
        pts.forEach { area.line(to: $0) }
        area.line(to: NSPoint(x: pts[pts.count - 1].x, y: r.maxY))
        area.close()
        color.withAlphaComponent(0.25).setFill()
        area.fill()
        let line = NSBezierPath()
        line.move(to: pts[0])
        pts.dropFirst().forEach { line.line(to: $0) }
        line.lineWidth = 1
        line.lineJoinStyle = .round
        color.setStroke()
        line.stroke()
    }
}
