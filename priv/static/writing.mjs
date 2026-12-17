import {mime, normalize, paint, pasted, plain, read, restore, runs, selection, setProperties, slice, toggle} from "./writing_inline.mjs"
import {slash} from "./writing_menu.mjs"
import {toolbar} from "./writing_toolbar.mjs"

export function markdown(prefix, catalog) {
  const heading = /^#{1,6}$/.test(prefix)
  const type = heading ? "heading" : new Map([
    ["---", "divider"], [">", "quote"], ["-", "bullet_list"], ["*", "bullet_list"],
    ["1.", "numbered_list"], ["[]", "todo"], ["[ ]", "todo"], ["```", "code"],
  ]).get(prefix)
  if (!catalog.some(entry => entry.type === type)) {
    if (["bullet_list", "numbered_list"].includes(type) && catalog.some(entry => entry.type === "list")) {
      return {type: "list", attrs: {style: type === "bullet_list" ? "bulleted" : "numbered"}}
    }
    if (type === "todo" && catalog.some(entry => entry.type === "checklist")) return {type: "checklist", attrs: {items: [{text: "", done: false}]}}
    return null
  }
  return {type, attrs: heading ? {level: "h" + prefix.length, content: ""} : {}}
}

const active = new WeakMap()

function replayNativeInput(editor, queued, atEnd) {
  const text = queued.map(plain).join("\n")
  const form = editor.querySelector('.bv-block[aria-current="true"] > .bv-content > form[phx-change="block_view:update"]')
  if (!form || (!text && !form.querySelector(".bv-tasks-editor"))) return
  const field = [...form.elements].find(el =>
    (el instanceof HTMLTextAreaElement || (el instanceof HTMLInputElement && ["text", "url", "tel", "search"].includes(el.type))) &&
    !el.disabled && !el.readOnly && el.getClientRects().length)
  if (!field) return
  field.focus()
  if (!text) return
  const offset = atEnd ? field.value.length : 0
  field.setRangeText(text, offset, offset, "end")
  field.dispatchEvent(new Event("input", {bubbles: true}))
}

function mount(hook) {
  const host = hook.el
  const editor = host.closest("[data-block-view]")
  const {editorId: editor_id, id, kind} = host.dataset
  const catalog = JSON.parse(host.closest("[data-writing-catalog]")?.dataset.writingCatalog || "[]")
  const native = host.querySelector("[data-native]")
  const field = native.querySelector('[name="attrs[content]"]')
  const box = document.createElement("div")
  const margin = editor.hasAttribute("data-bv")
  box.className = margin ? "bv-writing bv-" + kind : "bv-writing"
  box.tabIndex = 0
  box.setAttribute("role", "textbox")
  box.setAttribute("aria-label", native.querySelector("label").textContent)
  box.setAttribute("aria-multiline", "true")
  box.setAttribute("aria-keyshortcuts", "Alt+F10")
  function presentation() {
    box.dataset.placeholder = kind !== "heading" ? "Start writing or press / for blocks"
      : host.dataset.level === "h1" ? "Untitled" : "Heading"
    if (host.dataset.level) box.dataset.level = host.dataset.level
    if (host.dataset.alignment) box.dataset.alignment = host.dataset.alignment
    else delete box.dataset.alignment
  }
  presentation()
  box.setAttribute("contenteditable", "plaintext-only")
  if (box.contentEditable !== "plaintext-only") return
  const controller = new AbortController()
  const signal = controller.signal
  let composing = false
  let pending = 0
  let transition = null
  const acceptedContent = () => normalize(runs(JSON.parse(host.dataset.content)))
  let lastSent = JSON.stringify(acceptedContent())

  function send(event, payload) {
    return hook.pushEvent("block_view:" + event, {editor_id, id, ...payload})
  }

  function publish(formatting = false) {
    if (composing) return
    const content = normalize(read(box))
    box.toggleAttribute("data-empty", !box.textContent)
    field.value = box.textContent
    const encoded = JSON.stringify(content)
    if (encoded === lastSent) return
    lastSent = encoded
    pending++
    const payload = {attrs: {content}}
    if (formatting && bar.hasAttribute("data-bv-inline")) payload.format = true
    send("update", payload).then(() => {
      pending--
      syncAcceptedContent()
    }, () => { pending-- })
  }

  function syncAcceptedContent() {
    presentation()
    if (pending || composing || !host.isConnected || editor.querySelector(".bv-error")) return
    const content = acceptedContent()
    lastSent = JSON.stringify(content)
    if (lastSent === JSON.stringify(normalize(read(box)))) return
    const saved = selection(box)
    paint(box, content)
    box.toggleAttribute("data-empty", !box.textContent)
    field.value = box.textContent
    if (saved && document.activeElement === box) restore(box, saved.anchor, saved.focus)
  }

  function replace(sel, replacement, anchor, focus = anchor, formatting = false) {
    const parts = read(box)
    paint(box, normalize([...slice(parts, 0, sel.start), ...replacement, ...slice(parts, sel.end)]))
    restore(box, anchor, focus)
    publish(formatting)
  }

  function insert(parts) {
    if (transition) {
      transition.at(-1).push(...parts)
      return
    }
    const sel = selection(box)
    if (sel) replace(sel, parts, sel.start + plain(parts).length)
  }

  function format(tag, sel) {
    if (!sel || sel.start === sel.end || composing) return
    const parts = slice(read(box), sel.start, sel.end)
    const next = typeof tag === "string" ? toggle(parts, tag) : setProperties(parts, tag)
    replace(sel, next, sel.anchor, sel.focus, true)
  }

  function queueUntilDestination(event, payload, atEnd = false) {
    if (transition) return
    transition = [[]]
    const finish = () => {
      const queued = transition
      transition = null
      const target = active.get(editor)
      if (!target) return replayNativeInput(editor, queued, atEnd)
      if (target.box !== box) {
        target.box.focus()
        restore(target.box, atEnd ? target.box.textContent.length : 0)
      }
      queued.forEach((parts, i) => {
        if (i) target.split(selection(target.box))
        if (parts.length) target.insert(parts)
      })
    }
    send(event, payload).then(finish, finish)
  }

  function split(sel) {
    if (transition) {
      transition.push([])
      return
    }
    if (!sel) return
    const text = box.textContent
    queueUntilDestination("split", {before: text.slice(0, sel.start), after: text.slice(sel.end)})
  }

  function shortcut(key, sel) {
    const text = box.textContent
    if (transition || !sel || sel.start !== sel.end || sel.end !== text.length) return false
    if (key === "/" && (!text || /\s$/.test(text)) && catalog.length) {
      slash(box, catalog, type => {
        if (!type) insert(runs("/"))
        else if (text) queueUntilDestination("insert", {type, after_id: id})
        else queueUntilDestination("transform", {type, attrs: {}})
      }, signal)
    } else if (key === " ") {
      const command = markdown(text, catalog)
      if (!command) return false
      queueUntilDestination("transform", ["quote", "code"].includes(command.type) ? {...command, attrs: {content: ""}} : command)
    } else return false
    return true
  }

  function eraseQueuedCharacter() {
    const parts = transition.at(-1)
    const text = plain(parts)
    if (!text) {
      if (transition.length > 1) transition.pop()
      return
    }
    const last = new Intl.Segmenter().segment(text).containing(text.length - 1)
    transition[transition.length - 1] = slice(parts, 0, last.index)
  }

  function keydown(event) {
    if (composing || event.isComposing || event.keyCode === 229) return
    const sel = selection(box)
    if (!sel) return
    const {key, shiftKey, altKey, ctrlKey, metaKey} = event
    const text = box.textContent
    const caret = sel.start === sel.end
    if (transition && key === "Backspace") {
      eraseQueuedCharacter()
    } else if (altKey && key === "F10" && !caret) {
      update()
      bar.querySelector("button:enabled")?.focus()
    } else if ((metaKey || ctrlKey) && !altKey && !caret && key.toLowerCase() === "k") {
      link()
    } else if (metaKey || ctrlKey) {
      const tag = {b: "strong", i: "em", u: "u", e: "code", x: shiftKey && "s"}[key.toLowerCase()]
      if (!tag || altKey || caret) return
      format(tag, sel)
    } else if (altKey) return
    else if (key === "Enter") {
      if (shiftKey) insert(runs("\n"))
      else split(sel)
    } else if (key === "Escape" && !bar.hidden && !bar.hasAttribute("data-bv-inline")) {
      escape()
    } else if (shiftKey || !caret) return
    else if (key === "Backspace" && !text) queueUntilDestination("remove_empty", {}, true)
    else if (key === "ArrowUp" && !sel.start) queueUntilDestination("navigate", {direction: "up"}, true)
    else if (key === "ArrowDown" && sel.end === text.length) queueUntilDestination("navigate", {direction: "down"})
    else if (!shortcut(key, sel)) return
    event.preventDefault()
  }

  function beforeinput(event) {
    if (composing || event.isComposing) return
    if (transition && event.inputType === "deleteContentBackward") {
      event.preventDefault()
      eraseQueuedCharacter()
    } else if (event.inputType === "insertText") {
      if (transition) {
        event.preventDefault()
        insert(runs(event.data || ""))
      } else if (shortcut(event.data, selection(box))) event.preventDefault()
    } else if (event.inputType === "insertParagraph" || event.inputType === "insertLineBreak") {
      event.preventDefault()
      const sel = selection(box)
      if (sel && event.inputType === "insertParagraph") split(sel)
      else insert(runs("\n"))
    } else if (event.inputType === "deleteContentBackward" && !box.textContent) {
      event.preventDefault()
      queueUntilDestination("remove_empty", {}, true)
    }
  }

  function copy(event) {
    const sel = selection(box)
    if (!sel || sel.start === sel.end || composing) return
    event.preventDefault()
    event.stopPropagation()
    const parts = slice(read(box), sel.start, sel.end)
    event.clipboardData.setData("text/plain", plain(parts))
    event.clipboardData.setData(mime, JSON.stringify(parts))
    if (event.type === "cut") replace(sel, [], sel.start)
  }

  native.hidden = true
  field.disabled = true
  host.append(box)
  paint(box, acceptedContent())
  box.toggleAttribute("data-empty", !box.textContent)
  const {bar, update, dismiss, escape, link} = toolbar(box, format, queueUntilDestination, catalog, signal)
  active.set(editor, {box, insert, split})
  box.addEventListener("keydown", keydown)
  box.addEventListener("beforeinput", beforeinput)
  box.addEventListener("input", event => {
    event.stopPropagation()
    if (!event.isComposing) publish()
  })
  box.addEventListener("compositionstart", () => { composing = true; dismiss() })
  box.addEventListener("compositionend", () => {
    composing = false
    publish()
    syncAcceptedContent()
  })
  box.addEventListener("copy", copy)
  box.addEventListener("cut", copy)
  box.addEventListener("paste", event => {
    event.preventDefault()
    event.stopPropagation()
    const parts = pasted(event.clipboardData)
    if (!composing && plain(parts)) insert(parts)
  })
  box.addEventListener("drop", event => event.preventDefault())
  box.focus()
  // LiveView restores the submitting slot button after mounting a new field.
  requestAnimationFrame(() => {
    if (box.isConnected && editor.contains(document.activeElement) && document.activeElement.closest(".bv-placement")) box.focus()
  })
  const row = box.closest("[data-block-id]")
  const offset = Number(row?.bvCaretOffset)
  restore(box, Number.isFinite(offset) ? Math.max(0, offset) : box.textContent.length)
  if (row) delete row.bvCaretOffset
  return {
    syncAcceptedContent,
    destroy() {
      controller.abort()
      if (active.get(editor)?.box === box) active.delete(editor)
    },
  }
}

export function writingHooks() {
  return {
    BlockViewWriting: {
      mounted() { this.writing = mount(this) },
      updated() { this.writing?.syncAcceptedContent() },
      destroyed() { this.writing?.destroy() },
    },
  }
}
