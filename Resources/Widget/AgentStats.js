// Variables used by Scriptable.
// These must be at the very top of the file. Do not edit.
// icon-color: deep-gray; icon-glyph: tachometer-alt;

// AgentStats: o widget do iPhone. Lê o AgentStats.json que a app do Mac grava no iCloud de minuto a minuto
// (Definições → Geral → Widget no iPhone). Só números: nada de títulos de sessões nem pastas.
// Funciona nos tamanhos pequeno, médio e grande, e no ecrã bloqueado.

const FILE = "AgentStats.json"
const BOOKMARK = "AgentStats"          // Scriptable → Definições → File Bookmarks, se o ficheiro estiver no iCloud Drive
const STALE_MINUTES = 10   // mais do que isto sem leitura: o Mac está a dormir ou desligado

const pt = Device.language().startsWith("pt")
const T = pt ? {
  working: "a trabalhar", needYou: "precisa de ti", needYouMany: "precisam de ti", noAgents: "Sem agentes ativos",
  memory: "Memória", memoryShort: "RAM", temp: "Temp.", battery: "Bateria", today: "Hoje", tokens: "tokens",
  open: "agente aberto", openMany: "agentes abertos", noLimits: "Sem limites lidos ainda",
  sizeSmall: "Pequeno", sizeMedium: "Médio", sizeLarge: "Grande",
  missingTitle: "Sem dados do Mac",
  missing: "No Mac: AgentStats → Definições → Geral → Widget no iPhone.",
  bookmark: "Ou cria um File Bookmark chamado \"AgentStats\" para a pasta iCloud Drive/AgentStats.",
} : {
  working: "working", needYou: "needs you", needYouMany: "need you", noAgents: "No active agents",
  memory: "Memory", memoryShort: "RAM", temp: "Temp", battery: "Battery", today: "Today", tokens: "tokens",
  open: "agent open", openMany: "agents open", noLimits: "No limits read yet",
  sizeSmall: "Small", sizeMedium: "Medium", sizeLarge: "Large",
  missingTitle: "No data from the Mac",
  missing: "On the Mac: AgentStats → Settings → General → iPhone widget.",
  bookmark: "Or create a File Bookmark named \"AgentStats\" for the iCloud Drive/AgentStats folder.",
}

const C = {
  // As cores do sistema (label, secondaryLabel, systemBackground): o widget fica igual aos da Apple.
  text: Color.dynamic(new Color("#000000"), new Color("#ffffff")),
  secondary: Color.dynamic(new Color("#3c3c43", 0.6), new Color("#ebebf5", 0.6)),
  background: Color.dynamic(new Color("#ffffff"), new Color("#1c1c1e")),
  accent: new Color("#0A84FF"),
  working: new Color("#30D158"),
  attention: new Color("#FF453A"),
  warning: new Color("#FF9F0A"),
}

// MARK: Dados

async function load() {
  const fm = FileManager.iCloud()
  const candidates = [fm.joinPath(fm.documentsDirectory(), FILE)]
  if (fm.bookmarkExists(BOOKMARK)) candidates.push(fm.joinPath(fm.bookmarkedPath(BOOKMARK), FILE))
  for (const path of candidates) {
    if (!fm.fileExists(path)) continue
    try {
      await fm.downloadFileFromiCloud(path)
      const data = JSON.parse(fm.readString(path))
      data.updatedAt = new Date(data.updatedAt)
      for (const l of data.limits || []) if (l.resetsAt) l.resetsAt = new Date(l.resetsAt)
      return data
    } catch (e) { /* tenta o seguinte */ }
  }
  return null
}

// MARK: Peças

const D = { // grelha de 4
  pad: 14, gap: 8, small: 4,
}

// Uma só família de letra (arredondada, como os widgets do sistema), quatro tamanhos.
function font(size, weight = "regular") {
  const map = {
    regular: Font.regularRoundedSystemFont, medium: Font.mediumRoundedSystemFont,
    semibold: Font.semiboldRoundedSystemFont, bold: Font.boldRoundedSystemFont,
  }
  const f = map[weight]
  if (typeof f === "function") return f.call(Font, size)
  return weight === "regular" ? Font.systemFont(size) : weight === "medium" ? Font.mediumSystemFont(size) : Font.boldSystemFont(size)
}

function text(stack, value, size, color = C.text, weight = "regular") {
  const t = stack.addText(String(value))
  t.font = font(size, weight)
  t.textColor = color
  t.lineLimit = 1
  return t
}

function symbol(stack, name, size, color) {
  const s = SFSymbol.named(name)
  if (!s) return null
  s.applyFont(Font.systemFont(size))
  const img = stack.addImage(s.image)
  img.imageSize = new Size(size, size)
  img.tintColor = color
  return img
}

/// Cor só com significado: azul normal, laranja a partir de 75 %, vermelho a partir de 90 %.
function heat(percent) {
  return percent >= 90 ? C.attention : percent >= 75 ? C.warning : C.accent
}
function tempHeat(c) {
  return c >= 90 ? C.attention : c >= 80 ? C.warning : C.accent
}

/// Os nomes dos limites vêm do Mac na língua dele: aqui ficam na do iPhone.
function windowLabel(label) {
  const toEn = [[/horas?\b/g, "h"], [/^Semana/, "Week"], [/^Sessão/, "Session"], [/(\d+) dias?\b/, "$1d"]]
  const toPt = [[/hours?\b/g, "h"], [/^Week/, "Semana"], [/^Session/, "Sessão"], [/(\d+) days?\b/, "$1 d"]]
  let out = label
  for (const [re, rep] of (pt ? toPt : toEn)) out = out.replace(re, rep)
  return out.replace(/(\d+) h\b/, "$1h")
}

function compact(n) {
  if (n >= 1e9) return (n / 1e9).toFixed(1).replace(/\.0$/, "") + (pt ? " mM" : "B")
  if (n >= 1e6) return (n / 1e6).toFixed(1).replace(/\.0$/, "").replace(".", pt ? "," : ".") + "M"
  if (n >= 1e3) return Math.round(n / 1e3) + "K"
  return String(n)
}

function hm(date) {
  return String(date.getHours()).padStart(2, "0") + ":" + String(date.getMinutes()).padStart(2, "0")
}

/// "14:30" hoje, "amanhã 09:00", "qui 09:00" nesta semana.
function resetText(date) {
  if (!date) return ""
  const now = new Date()
  const days = Math.floor((new Date(date.toDateString()) - new Date(now.toDateString())) / 86400000)
  if (days <= 0) return hm(date)
  if (days === 1) return (pt ? "amanhã " : "tmrw ") + hm(date)
  const names = pt ? ["dom", "seg", "ter", "qua", "qui", "sex", "sáb"] : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  return names[date.getDay()] + " " + hm(date)
}

/// Um anel de progresso desenhado (o Scriptable não tem Gauge). O fundo do anel é neutro, para servir
/// no modo claro e no escuro; os números vão por cima, em texto do widget, com a cor certa em cada modo.
function ringImage(fraction, color, size, line) {
  const scale = 3
  const ctx = new DrawContext()
  ctx.size = new Size(size * scale, size * scale)
  ctx.opaque = false
  ctx.respectScreenScale = false
  const lw = line * scale, c = size * scale / 2, r = c - lw / 2
  const arc = (from, to, col) => {
    const steps = Math.max(2, Math.ceil(Math.abs(to - from) * 60))
    const path = new Path()
    for (let i = 0; i <= steps; i++) {
      const a = from + (to - from) * i / steps
      const p = new Point(c + r * Math.cos(a), c + r * Math.sin(a))
      i === 0 ? path.move(p) : path.addLine(p)
    }
    ctx.addPath(path); ctx.setStrokeColor(col); ctx.setLineWidth(lw); ctx.strokePath()
    // pontas redondas
    for (const a of [from, to]) {
      ctx.setFillColor(col)
      ctx.fillEllipse(new Rect(c + r * Math.cos(a) - lw / 2, c + r * Math.sin(a) - lw / 2, lw, lw))
    }
  }
  const start = -Math.PI / 2
  arc(start, start + 2 * Math.PI - 0.0001, new Color("#8e8e93", 0.25))
  const f = Math.max(0, Math.min(1, fraction))
  if (f > 0.005) arc(start, start + 2 * Math.PI * f, color)
  return ctx.getImage()
}

/// Anel com o valor ao centro e o nome por baixo.
function ring(parent, value, label, fraction, color, size) {
  const col = parent.addStack()
  col.layoutVertically()
  col.centerAlignContent()
  const box = col.addStack()
  box.size = new Size(size, size)
  box.backgroundImage = ringImage(fraction, color, size, Math.max(4, size * 0.11))
  box.centerAlignContent()
  box.addSpacer()
  const v = text(box, value, Math.round(size * 0.27), C.text, "semibold")
  v.minimumScaleFactor = 0.6
  box.addSpacer()
  col.addSpacer(D.small)
  const row = col.addStack()
  row.size = new Size(size, 0)
  row.addSpacer()
  const t = text(row, label, 10, C.secondary, "medium")
  t.minimumScaleFactor = 0.7
  row.addSpacer()
  return col
}

/// `gap` nil: os anéis espalham-se pela largura toda (grande); com um número, ficam juntos (pequeno e médio).
function systemRings(parent, d, size, withBattery, gap = null) {
  const row = parent.addStack()
  row.centerAlignContent()
  const space = () => gap == null ? row.addSpacer() : row.addSpacer(gap)
  ring(row, Math.round(d.cpu) + "%", "CPU", d.cpu / 100, heat(d.cpu), size)
  space()
  ring(row, Math.round(d.memory) + "%", T.memoryShort, d.memory / 100, heat(d.memory), size)
  if (d.temperature != null) {
    space()
    ring(row, Math.round(d.temperature) + "°", T.temp, d.temperature / 105, tempHeat(d.temperature), size)
  }
  if (withBattery && d.battery != null) {
    space()
    const low = d.battery <= 20 && !d.charging
    ring(row, Math.round(d.battery) + "%", d.charging ? "⚡︎ " + T.battery : T.battery, d.battery / 100, low ? C.attention : C.working, size)
  }
  return row
}

/// O estado dos agentes numa linha: o mais urgente primeiro.
function agentsLine(stack, d, size = 13) {
  const row = stack.addStack()
  row.centerAlignContent()
  if (d.agentsNeedYou > 0) {
    symbol(row, "hand.raised.fill", size, C.attention)
    row.addSpacer(D.small + 1)
    text(row, d.agentsNeedYou + " " + (d.agentsNeedYou === 1 ? T.needYou : T.needYouMany), size, C.attention, "semibold")
  } else if (d.agentsWorking > 0) {
    symbol(row, "circle.fill", size - 5, C.working)
    row.addSpacer(D.small + 1)
    text(row, d.agentsWorking + " " + T.working, size, C.text, "semibold")
  } else {
    symbol(row, "moon.zzz.fill", size - 1, C.secondary)
    row.addSpacer(D.small + 1)
    text(row, T.noAgents, size, C.secondary, "medium")
  }
  return row
}

function bar(stack, fraction, color, width, height = 5) {
  const ctx = new DrawContext()
  ctx.size = new Size(width, height)
  ctx.opaque = false
  ctx.respectScreenScale = true
  const track = new Path()
  track.addRoundedRect(new Rect(0, 0, width, height), height / 2, height / 2)
  ctx.addPath(track); ctx.setFillColor(new Color("#8e8e93", 0.25)); ctx.fillPath()
  const f = Math.max(0, Math.min(1, fraction))
  if (f > 0) {
    const fill = new Path()
    fill.addRoundedRect(new Rect(0, 0, Math.max(height, width * f), height), height / 2, height / 2)
    ctx.addPath(fill); ctx.setFillColor(color); ctx.fillPath()
  }
  const img = stack.addImage(ctx.getImage())
  img.imageSize = new Size(width, height)
  return img
}

/// Um limite: "Claude · 5 horas" e a percentagem, a barra, e quando renova.
function limitRow(parent, l, width) {
  const col = parent.addStack()
  col.layoutVertically()
  const top = col.addStack()
  top.size = new Size(width, 0)
  text(top, l.provider + " · " + windowLabel(l.label), 11, C.secondary, "medium")
  top.addSpacer()
  text(top, Math.round(l.usedPercent) + "%", 11, l.usedPercent >= 75 ? heat(l.usedPercent) : C.text, "semibold")
  col.addSpacer(3)
  bar(col, l.usedPercent / 100, heat(l.usedPercent), width)
  if (l.resetsAt) {
    col.addSpacer(2)
    text(col, (pt ? "renova " : "resets ") + resetText(l.resetsAt), 9, C.secondary)
  }
  return col
}

function todayLine(parent, d, size = 11) {
  const row = parent.addStack()
  row.centerAlignContent()
  text(row, T.today + " ", size, C.secondary)
  text(row, compact(d.tokensToday), size, C.text, "semibold")
  text(row, " " + T.tokens, size, C.secondary)
  if (d.costToday >= 0.01) text(row, " · ~$" + d.costToday.toFixed(2).replace(".", pt ? "," : "."), size, C.secondary)
  return row
}

function header(w, d, stale) {
  const row = w.addStack()
  row.centerAlignContent()
  symbol(row, "gauge.with.dots.needle.33percent", 12, C.secondary)
  row.addSpacer(D.small)
  text(row, "Mac", 12, C.secondary, "semibold")
  row.addSpacer()
  if (stale) {
    symbol(row, "moon.fill", 10, C.warning)
    row.addSpacer(3)
  }
  const date = row.addDate(d.updatedAt)
  date.applyTimeStyle()
  date.font = font(11, "medium")
  date.textColor = stale ? C.warning : C.secondary
  return row
}

function base() {
  const w = new ListWidget()
  w.backgroundColor = C.background
  w.setPadding(D.pad, D.pad, D.pad, D.pad)
  return w
}

// MARK: Tamanhos

function small(d, stale) {
  const w = base()
  header(w, d, stale)
  w.addSpacer(D.gap + 2)
  agentsLine(w, d, 13)
  w.addSpacer()
  systemRings(w, d, 36, false)
  w.addSpacer()
  todayLine(w, d, 10)
  return w
}


function medium(d, stale) {
  const w = base()
  header(w, d, stale)
  w.addSpacer(D.gap + 2)
  const cols = w.addStack()
  cols.topAlignContent()

  const left = cols.addStack()
  left.layoutVertically()
  agentsLine(left, d, 13)
  left.addSpacer(D.gap + 4)
  systemRings(left, d, 38, false, 10)

  cols.addSpacer()

  const right = cols.addStack()
  right.layoutVertically()
  const limits = (d.limits || []).slice(0, 2)
  if (limits.length === 0) {
    text(right, T.noLimits, 11, C.secondary)
  }
  for (const l of limits) { limitRow(right, l, 132); right.addSpacer(D.gap) }
  right.addSpacer()
  todayLine(right, d, 10)
  return w
}

function large(d, stale) {
  const w = base()
  header(w, d, stale)
  w.addSpacer(D.gap + 4)
  agentsLine(w, d, 15)
  const counts = w.addStack()
  counts.addSpacer(21)
  const parts = []
  if (d.agentsWorking > 0 && d.agentsNeedYou > 0) parts.push(d.agentsWorking + " " + T.working)
  parts.push(d.agentsOpen + " " + (d.agentsOpen === 1 ? T.open : T.openMany))
  text(counts, parts.join(" · "), 11, C.secondary)
  w.addSpacer(D.pad)
  systemRings(w, d, 54, true)
  w.addSpacer(D.pad + 2)
  const limits = (d.limits || []).slice(0, 4)
  const grid = w.addStack()
  grid.layoutVertically()
  for (let i = 0; i < limits.length; i += 2) {
    const row = grid.addStack()
    limitRow(row, limits[i], 138)
    if (limits[i + 1]) { row.addSpacer(); limitRow(row, limits[i + 1], 138) }
    grid.addSpacer(D.gap)
  }
  if (limits.length === 0) text(grid, T.noLimits, 11, C.secondary)
  w.addSpacer()
  todayLine(w, d, 12)
  return w
}

// Ecrã bloqueado: o sistema pinta tudo numa só cor, por isso a hierarquia é só de peso e tamanho.
function rectangular(d) {
  const w = new ListWidget()
  const top = w.addStack()
  top.centerAlignContent()
  if (d.agentsNeedYou > 0) {
    symbol(top, "hand.raised.fill", 12, Color.white()); top.addSpacer(4)
    text(top, d.agentsNeedYou + " " + (d.agentsNeedYou === 1 ? T.needYou : T.needYouMany), 13, Color.white(), "bold")
  } else {
    symbol(top, "gauge.with.dots.needle.33percent", 12, Color.white()); top.addSpacer(4)
    text(top, d.agentsWorking > 0 ? d.agentsWorking + " " + T.working : "Mac", 13, Color.white(), "bold")
  }
  w.addSpacer(2)
  text(w, "CPU " + Math.round(d.cpu) + "%  RAM " + Math.round(d.memory) + "%" + (d.temperature != null ? "  " + Math.round(d.temperature) + "°" : ""), 12, Color.white(), "medium")
  const l = (d.limits || [])[0]
  if (l) {
    w.addSpacer(3)
    bar(w, l.usedPercent / 100, Color.white(), 120, 4)
  }
  return w
}

function circular(d) {
  const w = new ListWidget()
  const needYou = d.agentsNeedYou > 0
  const box = w.addStack()
  box.size = new Size(58, 58)
  box.backgroundImage = ringImage(needYou ? 1 : d.cpu / 100, Color.white(), 58, 5)
  box.layoutVertically()
  box.centerAlignContent()
  box.addSpacer()
  const a = box.addStack(); a.addSpacer(); text(a, needYou ? "✋" + d.agentsNeedYou : Math.round(d.cpu) + "", 15, Color.white(), "bold"); a.addSpacer()
  const b = box.addStack(); b.addSpacer(); text(b, needYou ? "Mac" : "CPU", 9, Color.white(), "medium"); b.addSpacer()
  box.addSpacer()
  return w
}

function inline(d) {
  const w = new ListWidget()
  const parts = []
  if (d.agentsNeedYou > 0) parts.push("✋" + d.agentsNeedYou)
  else if (d.agentsWorking > 0) parts.push("●" + d.agentsWorking)
  parts.push("CPU " + Math.round(d.cpu) + "%", "RAM " + Math.round(d.memory) + "%")
  text(w, parts.join(" · "), 12)
  return w
}

function missing() {
  const w = base()
  const top = w.addStack()
  top.centerAlignContent()
  symbol(top, "icloud.slash", 14, C.secondary); top.addSpacer(6)
  text(top, T.missingTitle, 13, C.text, "semibold")
  w.addSpacer(D.gap)
  const a = text(w, T.missing, 11, C.secondary); a.lineLimit = 4
  w.addSpacer(D.small)
  const b = text(w, T.bookmark, 10, C.secondary); b.lineLimit = 4
  return w
}

// MARK: Arranque

const d = await load()
const family = config.widgetFamily || args.widgetParameter || "medium"
let widget
if (!d) {
  widget = missing()
} else {
  const stale = (Date.now() - d.updatedAt.getTime()) / 60000 > STALE_MINUTES
  switch (family) {
    case "small": widget = small(d, stale); break
    case "large": case "extraLarge": widget = large(d, stale); break
    case "accessoryRectangular": widget = rectangular(d); break
    case "accessoryCircular": widget = circular(d); break
    case "accessoryInline": widget = inline(d); break
    default: widget = medium(d, stale)
  }
}
// O iOS decide quando atualiza; pede-se de 5 em 5 minutos.
widget.refreshAfterDate = new Date(Date.now() + 5 * 60 * 1000)

if (config.runsInWidget) {
  Script.setWidget(widget)
} else {
  // Dentro da app: pergunta que tamanho mostrar, para se verem todos.
  const pick = new Alert()
  pick.title = "AgentStats"
  for (const s of [T.sizeSmall, T.sizeMedium, T.sizeLarge]) pick.addAction(s)
  pick.addCancelAction(pt ? "Cancelar" : "Cancel")
  const i = await pick.presentSheet()
  if (i === 0) await (d ? small(d, false) : missing()).presentSmall()
  else if (i === 2) await (d ? large(d, false) : missing()).presentLarge()
  else if (i === 1) await widget.presentMedium()
}
Script.complete()
