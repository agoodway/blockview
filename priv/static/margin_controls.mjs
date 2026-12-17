import {confirmAction} from "./confirmation.mjs"
import {filterCatalog} from "./writing_menu.mjs"

const grip = row => row?.querySelector(":scope > .bv-gutter [data-bv-grip]")
const selected = root => root.querySelector('.bv-block[aria-current="true"]')
const writingTools = ".bv-format, .bv-form-panel, .bv-slash"
const interactive = [
  "a", "button", "label", "input", "select", "textarea", "form", "summary", "iframe",
  "audio", "video", "[tabindex]", "[contenteditable]", "[phx-click]", "[data-bv-interactive]",
  '[role="button"]', '[role="link"]', '[role="tab"]', '[role="checkbox"]',
].join(",")

function choose(picker, option) {
  const field = picker.querySelector("input")
  picker.querySelector('[aria-selected="true"]')?.setAttribute("aria-selected", "false")
  if (!option) return field.removeAttribute("aria-activedescendant")
  field.setAttribute("aria-activedescendant", option.id)
  option.setAttribute("aria-selected", "true")
  option.scrollIntoView({block: "nearest"})
}

function filter(picker, category = picker.querySelector('[aria-pressed="true"]').dataset.category) {
  const catalog = JSON.parse(picker.closest("[data-writing-catalog]").dataset.writingCatalog)
  const matches = new Set(filterCatalog(catalog, picker.querySelector("input").value).map(entry => entry.type))
  for (const button of picker.querySelectorAll("[data-category]")) {
    button.setAttribute("aria-pressed", String(button.dataset.category === category))
  }
  for (const group of picker.querySelectorAll("[data-group]")) {
    for (const item of group.querySelectorAll('[role="option"]')) {
      item.hidden = !!(category && category !== group.dataset.group) || !matches.has(item.getAttribute("phx-value-type"))
    }
    group.hidden = !group.querySelector('[role="option"]:not([hidden])')
  }
  const first = picker.querySelector('[role="option"]:not([hidden])')
  picker.querySelector('[role="status"]').hidden = !!first
  choose(picker, first)
}

function navigate(event, panel) {
  const picker = panel.matches(".bv-picker")
  const items = [...panel.querySelectorAll(picker ? '[role="option"]:not([hidden])' : "[role=menuitem]:enabled:not([hidden])")]
  const index = items.findIndex(item => picker ? item.getAttribute("aria-selected") === "true" : item === document.activeElement)
  const key = event.key
  let next
  if (key === "ArrowDown") next = items[(index + 1) % items.length]
  else if (key === "ArrowUp") next = items[(index + items.length - 1) % items.length]
  else if (picker && key === "Enter") items[index]?.click()
  else if (picker) return
  else if (key === "Home") next = items[0]
  else if (key === "End") next = items.at(-1)
  else if (/^\p{L}$/u.test(key)) {
    next = [...items.slice(index + 1), ...items].find(item =>
      item.textContent.trim().toLowerCase().startsWith(key.toLowerCase()))
  } else return
  event.preventDefault()
  if (next) picker ? choose(panel, next) : next.focus()
}

function caretOffset(content, x, y) {
  const point = document.caretPositionFromPoint?.(x, y)
  const range = point ? document.createRange() : document.caretRangeFromPoint?.(x, y)
  if (!range) return
  if (point) range.setStart(point.offsetNode, point.offset)
  if (!content.contains(range.startContainer)) return
  range.setStart(content, 0)
  return range.toString().trimStart().length
}

function mount(hook) {
  const root = hook.el
  const controller = new AbortController()
  const {signal} = controller
  const viewport = window.visualViewport
  const mobile = () => root.clientWidth <= 600
  const send = (event, row, values = {}) => hook.pushEvent("block_view:" + event, {
    editor_id: root.id, id: row?.dataset.blockId, ...values,
  })
  let row, trigger, pointer, applying, refocus, dirty = false, cancelClick = false

  function position() {
    const bottom = viewport ? window.innerHeight - viewport.height - viewport.offsetTop : 0
    root.style.setProperty("--bv-keyboard", Math.max(0, bottom) + "px")
    root.style.setProperty("--bv-visible-height", (viewport?.height ?? window.innerHeight) + "px")
    placePicker()
    const menu = root.querySelector(".bv-action-menu[open]")
    if (!menu || !trigger?.isConnected) return
    if (mobile()) {
      menu.style.removeProperty("left")
      menu.style.removeProperty("top")
      return
    }
    const rect = trigger.getBoundingClientRect()
    menu.style.left = Math.max(12, Math.min(rect.right + 6, innerWidth - menu.offsetWidth - 12)) + "px"
    menu.style.top = Math.max(12, Math.min(rect.top, innerHeight - menu.offsetHeight - 12)) + "px"
  }

  function placePicker() {
    const picker = root.querySelector(".bv-picker[data-anchored][open]")
    const anchor = picker && row?.isConnected && row
    if (!anchor) return
    const gutter = anchor.querySelector(":scope > .bv-gutter")?.getBoundingClientRect()
    const rect = anchor.getBoundingClientRect()
    const left = gutter?.width ? gutter.left : rect.left
    const below = innerHeight - rect.bottom - 18, above = rect.top - 18
    const height = Math.min(picker.scrollHeight, 420)
    const flip = below < height && above > below
    picker.style.left = Math.max(12, Math.min(left, innerWidth - picker.offsetWidth - 12)) + "px"
    picker.style.maxHeight = Math.max(200, Math.min(420, flip ? above : below)) + "px"
    picker.style.top = (flip ? Math.max(12, rect.top - 6 - picker.offsetHeight) : rect.bottom + 6) + "px"
  }

  function release() {
    grip(row)?.setAttribute("aria-expanded", "false")
    row?.removeAttribute("data-menu")
  }

  function dismiss(panel, restore = true) {
    panel.close()
    dirty = false
    applying = null
    release()
    if (panel.matches(".bv-picker,.bv-inspector")) send("close")
    if (restore) {
      const popover = trigger?.closest("[popover]")
      const opener = popover && document.querySelector('[popovertarget="' + CSS.escape(popover.id) + '"]')
      const fallback = grip(selected(root)) || root.querySelector(".bv-list")
      ;(opener || (trigger?.isConnected && trigger) || fallback)?.focus()
      if (panel.matches(".bv-picker")) refocus = document.activeElement
    }
  }

  function showActions(menu, converting = false) {
    const handle = grip(row)
    const allowed = row.parentElement.dataset.allowedTypes
    const choices = allowed ? JSON.parse(allowed) : JSON.parse(root.dataset.writingCatalog || "[]").map(item => item.type)
    for (const button of menu.querySelectorAll("[role=menuitem]")) {
      const destination = button.dataset.to
      button.hidden = converting
        ? !destination || !choices.includes(destination === "text" ? "text" : "heading")
        : !!destination
    }
    if (converting) {
      menu.querySelector("[role=menuitem]:not([hidden])")?.focus()
      return
    }
    menu.querySelector('[data-action="turn"]').hidden =
      !["text","heading"].includes(row.dataset.blockType) || !choices.some(type => ["text","heading"].includes(type))
    menu.querySelector('[data-action="paste"]').hidden = !root.hasAttribute("data-bv-clipboard")
    menu.querySelector('[data-action="up"]').disabled = !row.previousElementSibling
    menu.querySelector('[data-action="down"]').disabled = !row.nextElementSibling
    menu.querySelector('[data-action="settings"]').hidden = !handle.hasAttribute("data-settings")
    menu.querySelector('[data-action="move_to"]').hidden = !allowed
  }

  function menuFor(target, opener) {
    const menu = root.querySelector(".bv-action-menu")
    const handle = grip(target)
    if (!menu || !handle) return
    if (menu.open) {
      dismiss(menu, false)
      if (trigger === opener) return
    }
    trigger = opener
    row = target
    row.dataset.menu = "open"
    handle.setAttribute("aria-expanded", "true")
    showActions(menu)
    mobile() ? menu.showModal() : menu.show()
    position()
    menu.querySelector("[role=menuitem]").focus({preventScroll: true})
  }

  async function perform(action, target, destination) {
    const handle = grip(target)
    if (!handle) return
    const menu = root.querySelector(".bv-action-menu[open]")
    if (action === "turn") return showActions(menu, true)
    if (menu) dismiss(menu, false)
    row = target
    trigger = handle
    if (action === "convert") {
      const paragraph = destination === "text"
      await send("transform", target, {
        type: paragraph ? "text" : "heading", attrs: paragraph ? {} : {level: destination},
      })
    } else if (action === "copy" || action === "cut") {
      const sibling = target.nextElementSibling || target.previousElementSibling
      await send(action, target)
      root.querySelector(".bv-sr-only[aria-live]").textContent = action === "copy" ? "Block copied" : "Block cut"
      const next = action === "copy" ? handle : grip(sibling) || root.querySelector(".bv-list")
      next?.focus()
    } else if (action === "paste") {
      await send("paste", target, {after_id: target.dataset.blockId})
    } else if (action === "before") {
      await send("menu", target, {before: true})
    } else if (action === "delete") {
      const accepted = await confirmAction(root.querySelector(".bv-confirm"), {
        title: `Delete ${handle.dataset.label.toLowerCase()}?`,
        detail: "You can bring this block back with Undo.",
        action: "Delete",
      })
      if (!root.contains(target)) return
      if (!accepted) return handle.focus()
      const sibling = target.nextElementSibling || target.previousElementSibling || target.parentElement.closest(".bv-block")
      await send("delete", target)
      ;(grip(sibling) || document.getElementById("bv-add-" + root.id))?.focus()
    } else if (action === "up" || action === "down") {
      if (!(action === "up" ? target.previousElementSibling : target.nextElementSibling)) return
      await send("move", target, {direction: action})
      handle.focus()
      const siblings = [...target.parentElement.children]
      root.querySelector(".bv-sr-only[aria-live]").textContent =
        handle.dataset.label + ", block " + (siblings.indexOf(target) + 1) + " of " + siblings.length
    } else if (action === "move_to") {
      if (selected(root) !== target) await send("select", target)
      target.querySelector(":scope > .bv-move-panel")?.showModal()
    } else if (action === "select" && selected(root) === target) {
      const content = target.querySelector(":scope > .bv-content")
      const field = content.querySelector(".bv-writing") ||
        [...content.querySelectorAll("input:enabled,textarea:enabled,select:enabled")].find(el => el.getClientRects().length)
      field?.focus()
    } else {
      await send(action === "plus" ? "menu" : action, target)
    }
  }

  let backgroundPress
  function onBackground(el) {
    if (el === root || el.matches(".bv-list") && el.closest("[data-block-view]") === root) return true
    return !el.closest(`[data-block-view], dialog, [popover], .bv-path, ${interactive}, ${writingTools}`)
  }

  async function outside(event) {
    cancelClick = false
    backgroundPress = null
    if (document.querySelector(".bv-confirm[open]")) return
    const panel = root.querySelector(".bv-overlay[open]")
    if (!panel) {
      if (event.button === 0 && onBackground(event.target)) backgroundPress = selected(root)
      return
    }
    if (event.target.closest(writingTools)) return
    if (panel.contains(event.target)) {
      if (panel !== event.target) return
      const r = panel.getBoundingClientRect()
      if (event.clientX >= r.left && event.clientX <= r.right && event.clientY >= r.top && event.clientY <= r.bottom) return
    }
    if (panel === root.querySelector(".bv-action-menu") && trigger?.contains(event.target)) return
    if (dirty && panel.matches(".bv-inspector")) {
      cancelClick = true
      event.preventDefault()
      event.stopPropagation()
      const discard = await confirmAction(root.querySelector(".bv-confirm"), {
        title: "Discard settings changes?",
        detail: "The block will keep its previous settings.",
        action: "Discard",
      })
      if (discard && panel.isConnected && panel.open) dismiss(panel)
      return
    }
    dismiss(panel, false)
  }

  function click(event) {
    const el = event.target
    const panel = el.closest(".bv-overlay")
    const target = el.closest(".bv-block")
    if (el.closest("[data-block-view]") !== root) return
    if (panel && el.closest("[data-dismiss]")) return dismiss(panel)
    const category = el.closest("[data-category]")
    if (panel && category) {
      filter(panel, category.dataset.category)
      return panel.querySelector("input").focus()
    }
    const action = el.closest("[data-action]")
    if (action && action.closest(".bv-action-menu,.bv-touch-strip")) return perform(action.dataset.action, target || row, action.dataset.to)
    if (panel || el.closest(writingTools) || event.defaultPrevented) return
    if (el.closest("[data-bv-layers]")) return menuFor(target || selected(root) || root.querySelector(".bv-block"), el.closest("[data-bv-layers]"))
    if (!target) return
    if (event.detail && pointer && Math.hypot(event.clientX - pointer.clientX, event.clientY - pointer.clientY) >= 6) return
    if (el.closest("[data-bv-grip]")) return menuFor(target, grip(target))
    if (el.closest("[data-bv-plus]")) {
      trigger = el.closest("[data-bv-plus]")
      return
    }
    const content = el.closest(".bv-content")
    if (!content || !grip(target) || selected(root) === target || !window.getSelection().isCollapsed) return
    const control = el.closest(interactive)
    if (control && content.contains(control)) return
    const offset = caretOffset(content, event.clientX, event.clientY)
    if (offset != null) target.bvCaretOffset = offset
    send("select", target)
  }

  function keydown(event) {
    if (event.defaultPrevented || event.isComposing || event.keyCode === 229 || event.target.closest(writingTools)) return
    const panel = event.target.closest(".bv-overlay[open]")
    const target = event.target.closest(".bv-block")
    const {key, shiftKey, altKey} = event
    if (panel) {
      if (event.target.matches("[data-to]") && ["Escape", "ArrowLeft"].includes(key)) {
        event.preventDefault()
        showActions(panel)
        panel.querySelector('[data-action="turn"]').focus()
      } else if (key === "ArrowRight" && event.target.dataset.action === "turn") {
        event.preventDefault()
        showActions(panel, true)
      } else if (key === "Escape") {
        event.preventDefault()
        dismiss(panel)
      } else if (key === "Tab" && panel.matches(".bv-action-menu:not(:modal)")) {
        dismiss(panel)
      } else if (panel.matches(".bv-action-menu") || (panel.matches(".bv-picker") && event.target.matches("input"))) {
        navigate(event, panel)
      }
    } else if (grip(target)) {
      if ((event.ctrlKey || event.metaKey) && key.toLowerCase() === "d") perform("duplicate", target)
      else if (shiftKey && key === "F10") menuFor(target, grip(target))
      else if (altKey && shiftKey && ["ArrowUp", "ArrowDown"].includes(key)) perform(key === "ArrowUp" ? "up" : "down", target)
      else if (key === "Escape" && selected(root) === target) {
        grip(target).focus()
        send("deselect", target)
      } else return
      event.preventDefault()
    }
  }

  function update() {
    root.toggleAttribute("data-bv-inactive", inactive)
    if (refocus && !root.querySelector(".bv-picker")) {
      if (document.activeElement === document.body && refocus.isConnected) refocus.focus({preventScroll: true})
      refocus = null
    }
    if (row && !row.isConnected) root.querySelector(".bv-action-menu[open]")?.close()
    const panel = root.querySelector(".bv-picker,.bv-inspector")
    if (applying && !applying.isConnected) {
      applying = null
      trigger?.focus()
    }
    if (!panel) return
    if (panel.open) {
      panel.querySelector('[aria-invalid="true"]')?.focus()
      return
    }
    dirty = false
    row = selected(root)
    if (panel.matches(".bv-picker")) {
      const anchored = !mobile() && !!row && !!trigger?.closest?.(".bv-gutter") && row.contains(trigger)
      trigger = row?.querySelector(":scope > .bv-gutter [data-bv-plus]") ||
        (trigger?.getAttribute("phx-click") === "block_view:menu" && trigger) ||
        document.getElementById("bv-add-" + root.id)
      panel.toggleAttribute("data-anchored", anchored)
      panel.removeAttribute("style")
      if (anchored) panel.show()
      else panel.showModal()
      panel.querySelector("input").focus({preventScroll: anchored})
      filter(panel)
      placePicker()
    } else {
      trigger = grip(row)
      if (root.clientWidth >= 1140 && innerWidth >= 1140) panel.show()
      else panel.showModal()
      panel.querySelector("select, input:not([type=hidden])")?.focus()
    }
  }

  let inactive = false
  function trackEditor(event) {
    const editor = event.target.closest("[data-block-view]")
    if (!editor) return
    inactive = editor !== root
    root.toggleAttribute("data-bv-inactive", inactive)
  }

  document.addEventListener("focusin", trackEditor, {signal})
  document.addEventListener("pointerdown", trackEditor, {signal, capture: true})
  root.addEventListener("pointerdown", event => { pointer = event }, {signal})
  root.addEventListener("click", click, {signal})
  root.addEventListener("keydown", keydown, {signal})
  root.addEventListener("cancel", event => {
    if (!event.target.matches(".bv-overlay")) return
    event.preventDefault()
    dismiss(event.target)
  }, {signal, capture: true})
  root.addEventListener("input", event => {
    if (event.target.matches(".bv-picker input") && !event.isComposing) {
      filter(event.target.closest(".bv-picker"))
      placePicker()
    }
    if (event.target.closest(".bv-inspector")) dirty = true
  }, {signal})
  root.addEventListener("reset", event => { if (event.target.closest(".bv-inspector")) dirty = false }, {signal})
  root.addEventListener("submit", event => {
    applying = event.target.closest(".bv-inspector")
    event.target.closest(".bv-move-panel")?.close()
  }, {signal})
  document.addEventListener("pointerdown", outside, {signal, capture: true})
  document.addEventListener("click", event => {
    if (cancelClick && event.detail) {
      cancelClick = false
      event.preventDefault()
      event.stopPropagation()
      return
    }
    const active = backgroundPress
    backgroundPress = null
    if (active && event.detail && onBackground(event.target) && window.getSelection().isCollapsed && selected(root) === active) {
      send("deselect", active)
    }
    const add = event.target.closest('[phx-click="block_view:menu"]')
    if (add?.getAttribute("phx-value-editor_id") === root.id) trigger = add
    const opener = event.target.closest("[data-bv-layers]")
    if (opener?.dataset.bvLayers === root.id && !root.contains(opener)) {
      menuFor(selected(root) || root.querySelector(".bv-block"), opener)
    }
  }, {signal, capture: true})
  window.addEventListener("scroll", position, {signal, capture: true, passive: true})
  viewport?.addEventListener("resize", position, {signal})
  viewport?.addEventListener("scroll", position, {signal})
  const resize = new ResizeObserver(position)
  resize.observe(root)
  position()
  update()
  hook.sync = update
  hook.cleanup = () => { controller.abort(); resize.disconnect() }
}

export function marginHooks() {
  return {
    BlockViewMargin: {
      mounted() { mount(this) },
      updated() { this.sync() },
      destroyed() { this.cleanup() },
    },
  }
}
