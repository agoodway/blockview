import {colors, formats, property, read, restore, selection, slice, validLink} from "./writing_inline.mjs"
import {element, followViewport, icon, position, visible} from "./writing_menu.mjs"

const paths = {
  code: "m7 7-5 5 5 5M17 7l5 5-5 5m-3-13-4 16",
  link: "M10 13a5 5 0 0 0 7 0l3-3a5 5 0 0 0-7-7l-2 2m3 6a5 5 0 0 0-7 0l-3 3a5 5 0 0 0 7 7l2-2",
  down: "m6 9 6 6 6-6", add: "M12 4v16M4 12h16",
  image: "M3 4h18v16H3ZM3 17l6-6 4 4 2-2 6 6M15 8a1 1 0 1 0 2 0 1 1 0 1 0-2 0",
  layers: "m2 7 10-5 10 5-10 5ZM2 12l10 5 10-5M2 17l10 5 10-5",
  undo: "M9 5 3 11l6 6M3 11h11a6 6 0 0 1 6 6v2",
  align: "M3 5h18M3 10h12M3 15h18M3 20h12",
}

function button(label, action, content = label) {
  const btn = element("button")
  btn.type = "button"
  btn.title = label
  btn.setAttribute("aria-label", label)
  btn.append(content)
  btn.onmousedown = event => event.preventDefault()
  btn.onclick = action
  return btn
}

function rove(event, group) {
  if (!["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return
  const buttons = [...group.querySelectorAll("button:enabled")]
  let next = buttons.indexOf(event.target) + (event.key === "ArrowLeft" ? -1 : 1)
  if (event.key === "Home") next = 0
  if (event.key === "End") next = buttons.length - 1
  event.preventDefault()
  event.target.tabIndex = -1
  const target = buttons[(next + buttons.length) % buttons.length]
  target.tabIndex = 0
  target.focus()
  if (target.role === "radio") target.click()
}

function linkPanel(panel, parts, apply) {
  const label = element("label", null, "Link destination")
  const input = element("input")
  input.type = "url"
  input.placeholder = "https://example.org"
  input.maxLength = 2048
  input.value = property(parts[0].marks, "link") || ""
  label.append(input)
  const error = element("small")
  error.setAttribute("role", "alert")
  function save() {
    const link = input.value.trim()
    if (validLink(link)) return apply({link})
    error.textContent = "Enter an HTTPS address without a username or password."
    input.setAttribute("aria-invalid", "true")
    input.focus()
  }
  const remove = button("Remove link", () => apply({link: null}))
  remove.disabled = !parts.some(part => property(part.marks, "link"))
  input.onkeydown = event => {
    if (event.key !== "Enter" || event.isComposing || event.keyCode === 229) return
    event.preventDefault()
    save()
  }
  const actions = element("div", "bv-format-actions")
  actions.append(remove, button("Apply", save))
  panel.append(label, error, actions)
}

function colorPanel(panel, parts, apply, cancel) {
  const patch = {}
  const preview = element("span", "bv-color-preview", parts.map(part => part.text).join("").slice(0, 40))
  panel.append(preview)
  for (const [key, name] of [["color", "Text"], ["highlight", "Highlight"]]) {
    const group = element("div", "bv-swatches")
    group.setAttribute("role", "radiogroup")
    group.setAttribute("aria-label", name)
    group.onkeydown = event => rove(event, group)
    const current = property(parts[0].marks, key)
    if (current) preview.setAttribute("data-bv-" + key, current)
    for (const value of [undefined, ...colors]) {
      const label = value ? value[0].toUpperCase() + value.slice(1) : "Default"
      const swatch = button(label, () => {
        patch[key] = value
        if (value) preview.setAttribute("data-bv-" + key, value)
        else preview.removeAttribute("data-bv-" + key)
        for (const option of group.children) {
          option.setAttribute("aria-checked", option === swatch)
          option.tabIndex = option === swatch ? 0 : -1
        }
        swatch.focus()
      }, "")
      swatch.setAttribute("role", "radio")
      swatch.setAttribute("aria-checked", value === current)
      swatch.tabIndex = value === current ? 0 : -1
      if (value) swatch.setAttribute("data-bv-" + key, value)
      group.append(swatch)
    }
    panel.append(element("span", null, name), group)
  }
  const actions = element("div", "bv-format-actions")
  actions.append(button("Cancel", cancel), button("Apply", () => apply(patch)))
  panel.append(actions)
}

export function toolbar(box, format, change, catalog, signal) {
  const editor = box.closest("[data-bv]")
  const host = box.parentElement
  const mobile = window.matchMedia("(max-width: 600px)")
  const dock = box.closest("[data-block-view]")?.querySelector("[data-bv-inline]")
  const floating = element("div", "bv-format")
  floating.hidden = true
  floating.setAttribute("role", "toolbar")
  floating.setAttribute("aria-label", dock ? "Mobile editing" : "Inline formatting")
  box.after(floating)
  const bar = dock || floating
  const has = type => catalog.some(entry => entry.type === type)
  let saved, range, panel, collapsed, escaped

  function dismiss() {
    panel?.remove()
    panel = null
    if (dock) {
      for (const btn of bar.querySelectorAll("button")) {
        btn.disabled = true
        btn.setAttribute("aria-pressed", "false")
      }
    }
    visible(floating, false)
  }
  function resume() {
    const previous = saved
    dismiss()
    box.focus({preventScroll: true})
    restore(box, previous.anchor, previous.focus)
    return previous
  }
  function escape() {
    escaped = resume()
    dismiss()
  }
  function apply(mark) {
    const previous = resume()
    format(mark, previous)
    update()
  }
  function open(name, build) {
    visible(floating, false)
    panel = element("div", "bv-form-panel")
    panel.setAttribute("role", "dialog")
    panel.setAttribute("aria-label", name)
    panel.oninput = panel.onchange = event => event.stopPropagation()
    panel.onkeydown = event => {
      event.stopPropagation()
      if (event.isComposing || event.keyCode === 229) return
      if (event.key === "Escape") {
        event.preventDefault()
        resume()
      }
    }
    build(panel)
    box.after(panel)
    visible(panel, true)
    position(panel, box, range)
    panel.querySelector("input, button:not([tabindex='-1'])")?.focus({preventScroll: true})
  }
  function selected() {
    return slice(read(box), saved.start, saved.end)
  }
  function link() {
    update()
    if (saved && !collapsed) open("Edit link", panel => linkPanel(panel, selected(), apply))
  }
  function color() {
    open("Color", panel => colorPanel(panel, selected(), apply, resume))
  }
  if (dock) {
    dock.addEventListener("mousedown", event => event.preventDefault(), {signal})
    dock.addEventListener("click", event => {
      const mark = event.target.closest("button:enabled")?.dataset.mark
      if (mark === "link") link()
      else if (mark === "color") color()
      else if (mark) apply(mark)
    }, {signal})
    signal.addEventListener("abort", dismiss)
  }
  function convert() {
    open("Convert block", panel => {
      function option(label, type, attrs) {
        panel.append(button(label, () => {
          resume()
          change("transform", {type, attrs})
        }))
      }
      if (has("text")) option("Paragraph", "text", {})
      if (has("heading")) {
        for (let i = 1; i <= 6; i++) option("Heading " + i, "heading", {level: "h" + i})
      }
    })
  }
  function align() {
    open("Heading alignment", panel => {
      for (const alignment of ["left", "center", "right"]) {
        panel.append(button("Align " + alignment, () => {
          resume()
          change("update", {attrs: {alignment}})
        }))
      }
    })
  }
  function tools(bar) {
    bar.toggleAttribute("data-caret", collapsed)
    bar.replaceChildren()
    if (collapsed) {
      const row = box.closest("[data-block-id]")
      bar.append(button("Insert block", () => row.querySelector("[data-bv-plus]")?.click(), icon(paths.add)))
      if (has("heading") || has("text")) bar.append(button("Text options", convert, "Aa"))
      if (has("image")) bar.append(button("Insert image", () => change("insert", {
        type: "image", after_id: host.dataset.id,
      }), icon(paths.image)))
      bar.append(button("More actions", () => editor.querySelector("[data-bv-layers]")?.click(), icon(paths.layers)))
      const undo = editor.querySelector('[phx-click="block_view:undo"]')
      if (undo) bar.append(button("Undo typing", () => undo.click(), icon(paths.undo)))
      bar.append(button("Dismiss keyboard", () => { dismiss(); box.blur() }, icon(paths.down)))
    } else {
      if (editor && (has("heading") || has("text"))) {
        const type = button("Convert block", convert, host.dataset.kind === "heading" ? "Heading" : "Text")
        type.append(icon(paths.down))
        type.className = "bv-format-type"
        bar.append(type)
      }
      for (const [tag, label] of Object.entries(formats)) {
        const btn = button(label, () => apply(tag), tag === "code" ? icon(paths.code) : {strong: "B", em: "I", u: "U", s: "S"}[tag])
        btn.dataset.mark = tag
        bar.append(btn)
      }
      bar.append(button("Link", link, icon(paths.link)))
      const palette = button("Color", color, "A")
      palette.className = "bv-format-color"
      palette.append(icon(paths.down))
      bar.append(palette)
      if (host.dataset.kind === "heading") bar.append(button("Alignment", align, icon(paths.align)))
    }
    for (const btn of bar.children) btn.tabIndex = btn === bar.firstChild ? 0 : -1
  }

  function reposition() {
    if (panel) position(panel, box, range)
    else if (!floating.hidden) position(floating, box, range)
  }
  function update(event) {
    const focused = document.activeElement
    if (bar.contains(focused) || floating.contains(focused) || panel?.contains(focused)) return
    const sel = selection(box)
    if (event?.type === "selectionchange" && escaped && escaped.anchor === sel?.anchor && escaped.focus === sel?.focus) return
    escaped = null
    if (focused !== box || !sel || (sel.start === sel.end && !(editor && mobile.matches))) {
      dismiss()
      return
    }
    saved = sel
    range = window.getSelection().getRangeAt(0).cloneRange()
    if (collapsed !== (sel.start === sel.end)) {
      collapsed = sel.start === sel.end
      if (collapsed && dock) dismiss()
      if (!dock || collapsed) tools(floating)
    }
    if (!collapsed) {
      const parts = selected()
      for (const btn of bar.querySelectorAll("[data-mark]")) {
        const mark = btn.dataset.mark
        btn.disabled = false
        btn.setAttribute("aria-pressed", parts.every(part =>
          part.marks.includes(mark) || property(part.marks, mark) ||
          (mark === "color" && property(part.marks, "highlight"))))
      }
    }
    visible(floating, !dock || collapsed)
    reposition()
  }
  for (const group of new Set([bar, floating])) group.addEventListener("keydown", event => {
    event.stopPropagation()
    if (event.key === "Escape") {
      event.preventDefault()
      escape()
    } else rove(event, group)
  }, {signal})
  document.addEventListener("selectionchange", update, {signal})
  box.addEventListener("focusout", () => {
    queueMicrotask(() => {
      if (box.isConnected && !host.contains(document.activeElement) && !dock?.contains(document.activeElement)) dismiss()
    })
  }, {signal})
  document.addEventListener("focusin", update, {signal})
  document.addEventListener("pointerdown", event => {
    if (panel && !panel.contains(event.target)) dismiss()
  }, {signal})
  mobile.addEventListener("change", update, {signal})
  followViewport(reposition, signal)
  return {bar, update, dismiss, escape, link}
}
