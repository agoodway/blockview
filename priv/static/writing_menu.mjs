import {restore, selection} from "./writing_inline.mjs"

export function filterCatalog(catalog, query) {
  const words = query.toLowerCase().trim().split(/\s+/)
  return catalog.filter(({label, type, category, description, keywords = []}) => {
    const value = [label, type, category, description, ...keywords].join(" ").toLowerCase()
    return words.every(word => value.includes(word))
  })
}

export function element(tag, className, text) {
  const el = document.createElement(tag)
  if (className) el.className = className
  if (text) el.textContent = text
  return el
}

export function icon(path) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg")
  const line = document.createElementNS(svg.namespaceURI, "path")
  line.setAttribute("d", path)
  svg.setAttribute("aria-hidden", "true")
  svg.setAttribute("viewBox", "0 0 24 24")
  svg.append(line)
  return svg
}

// Keep the editor's inherited theme and form ownership while escaping clipped columns.
export function visible(panel, open) {
  panel.hidden = !open
  if (!panel.showPopover) return
  if (open && !panel.matches(":popover-open")) {
    panel.popover = "manual"
    panel.showPopover()
  } else if (!open && panel.matches(":popover-open")) panel.hidePopover()
}

export function position(panel, box, range, above = true) {
  const viewport = window.visualViewport
  const x = viewport?.offsetLeft || 0
  const y = viewport?.offsetTop || 0
  const right = x + (viewport?.width || window.innerWidth)
  const bottom = y + (viewport?.height || window.innerHeight)
  panel.style.maxHeight = Math.max(0, bottom - y - 24) + "px"
  panel.style.maxWidth = Math.max(0, right - x - 24) + "px"
  if (panel.matches(".bv-format") && window.matchMedia("(max-width: 600px)").matches) {
    panel.style.maxWidth = right - x + "px"
    panel.style.left = x + "px"
    panel.style.top = bottom - panel.offsetHeight + "px"
    return
  }
  const rect = range.getBoundingClientRect()
  const target = rect.height ? rect : box.getBoundingClientRect()
  const {offsetWidth: width, offsetHeight: height} = panel
  const left = target.left + (above ? (target.width - width) / 2 : 0)
  const spaceAbove = target.top - y - 20
  const spaceBelow = bottom - target.bottom - 20
  const flip = above ? spaceAbove >= height || spaceAbove > spaceBelow
    : spaceBelow < height && spaceAbove > spaceBelow
  const top = flip ? target.top - height - 8 : target.bottom + 8
  panel.style.left = Math.max(x + 12, Math.min(left, right - width - 12)) + "px"
  panel.style.top = Math.max(y + 12, Math.min(top, bottom - height - 12)) + "px"
}

export function followViewport(update, signal) {
  window.addEventListener("resize", update, {signal})
  window.addEventListener("scroll", update, {signal, capture: true})
  window.visualViewport?.addEventListener("resize", update, {signal})
  window.visualViewport?.addEventListener("scroll", update, {signal})
}

const recent = new WeakMap()
const suggested = ["image", "heading", "quote", "callout", "columns", "text", "list", "checklist"]
const prefixes = {heading: "#", quote: ">", divider: "---", list: "-", checklist: "[]", code: "```"}

export function slash(box, catalog, choose, signal) {
  const saved = selection(box)
  const range = window.getSelection().getRangeAt(0).cloneRange()
  const editor = box.closest("[data-bv]")
  const icons = editor?.querySelector("template[data-writing-icons]")?.content
  const recentTypes = recent.get(editor) || []
  const popular = [...new Set([...recentTypes, ...suggested])]
  const entries = editor
    ? [...popular.map(type => catalog.find(entry => entry.type === type)).filter(Boolean),
       ...catalog.filter(entry => !popular.includes(entry.type))]
    : catalog
  const panel = element("div", "bv-slash")
  const search = element("div", "bv-slash-search")
  const input = element("input")
  const list = element("div")
  list.id = box.parentElement.id + "-options"
  list.setAttribute("role", "listbox")
  list.setAttribute("aria-label", "Blocks")
  input.placeholder = "Search blocks…"
  input.setAttribute("role", "combobox")
  input.setAttribute("aria-label", "Filter blocks")
  input.setAttribute("aria-expanded", "true")
  input.setAttribute("aria-autocomplete", "list")
  input.setAttribute("aria-controls", list.id)
  search.append(icon("M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0Zm-2 5 6 6"), input)
  panel.append(search, list, element("small", "bv-slash-hint", "↑ ↓  Navigate　 ↵  Insert　 Esc  Close"))
  box.after(panel)
  visible(panel, true)
  const controller = new AbortController()
  signal.addEventListener("abort", () => controller.abort(), {once: true, signal: controller.signal})
  let matches, index
  function close(refocus = true) {
    controller.abort()
    input.onblur = null
    panel.remove()
    if (refocus) {
      box.focus({preventScroll: true})
      restore(box, saved.anchor, saved.focus)
    }
  }
  function accept() {
    if (!matches.length) return
    const type = matches[index].type
    if (editor) recent.set(editor, [type, ...recentTypes.filter(t => t !== type)].slice(0, 2))
    close()
    choose(type)
  }
  function highlight(next, scroll = true) {
    index = next
    const items = list.querySelectorAll("[role=option]")
    items.forEach((item, i) => item.setAttribute("aria-selected", i === index))
    const item = items[index]
    if (item) {
      input.setAttribute("aria-activedescendant", item.id)
      if (scroll) item.scrollIntoView({block: "nearest"})
    }
  }
  function filter() {
    matches = filterCatalog(entries, input.value)
    list.replaceChildren()
    input.removeAttribute("aria-activedescendant")
    if (!matches.length) list.append(element("div", "bv-slash-empty", "No matching blocks"))
    let group = ""
    matches.forEach(({type, label, description}, i) => {
      if (editor && !input.value.trim()) {
        const next = recentTypes.includes(type) ? "Recent" : suggested.includes(type) ? "Suggested here" : "More blocks"
        if (group !== next) list.append(element("div", "bv-slash-group", group = next))
      }
      const item = element("div")
      item.id = list.id + "-" + i
      item.setAttribute("role", "option")
      item.setAttribute("aria-label", label)
      const meta = icons?.querySelector('[data-type="' + CSS.escape(type) + '"]')
      if (meta) item.append(meta.cloneNode(true))
      const title = element("span", null, label)
      if (meta && description) title.append(element("small", null, description))
      item.append(title)
      if (editor && prefixes[type]) item.append(element("kbd", null, prefixes[type]))
      item.onpointermove = event => {
        if (event.pointerType === "mouse" && index !== i) highlight(i, false)
      }
      item.onmousedown = event => event.preventDefault()
      item.onclick = () => { index = i; accept() }
      list.append(item)
    })
    list.scrollTop = 0
    highlight(0, false)
    position(panel, box, range, false)
  }
  input.onblur = () => close(false)
  input.oninput = event => { event.stopPropagation(); filter() }
  input.onchange = event => event.stopPropagation()
  input.onkeydown = event => {
    event.stopPropagation()
    if (event.isComposing || event.keyCode === 229) return
    if (event.key === "/" && !input.value) {
      close()
      choose(null)
    } else if (event.key === "Escape" || (event.key === "Backspace" && !input.value)) close()
    else if (event.key === "Enter") accept()
    else if (["ArrowDown", "ArrowUp"].includes(event.key) && matches.length) {
      const step = event.key === "ArrowDown" ? 1 : -1
      highlight((index + step + matches.length) % matches.length)
    } else return
    event.preventDefault()
  }
  followViewport(() => position(panel, box, range, false), controller.signal)
  filter()
  input.focus({preventScroll: true})
}
