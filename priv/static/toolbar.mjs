import {followViewport, position} from "./writing_menu.mjs"

// Keep search out of the editable DOM. A word may span several inline marks.
function matches(root, value) {
  if (!value) return []
  const pattern = new RegExp(value.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "giu")
  const hits = []
  for (const content of root.querySelectorAll(".bv-list .bv-content")) {
    const walker = document.createTreeWalker(content, NodeFilter.SHOW_TEXT)
    let text = ""
    const nodes = []
    while (walker.nextNode()) {
      const node = walker.currentNode
      const parent = node.parentElement
      if (parent.closest(".bv-content") !== content || parent.closest("button, label, [hidden], textarea, select, dialog") ||
          !parent.getClientRects().length) continue
      nodes.push({node, start: text.length})
      text += node.data
    }
    let i = 0
    for (const match of text.matchAll(pattern)) {
      const range = new Range()
      const end = match.index + match[0].length
      while (nodes[i + 1]?.start <= match.index) i++
      range.setStart(nodes[i].node, match.index - nodes[i].start)
      while (nodes[i + 1]?.start < end) i++
      range.setEnd(nodes[i].node, end - nodes[i].start)
      hits.push(range)
    }
  }
  return hits
}

function findInDocument(root, panel, signal) {
  const input = panel.querySelector("input")
  const result = panel.querySelector("span")
  let index = 0
  function find(step) {
    const hits = matches(root, input.value)
    const n = hits.length
    index = n ? (index + step + n) % n : 0
    result.textContent = !input.value ? "" : n ? (index + 1) + " of " + n : "No matches"
    for (const button of panel.querySelectorAll("button")) button.disabled = n < 2
    CSS.highlights?.delete("bv-match")
    const hit = hits[index]
    if (!hit) return
    if (CSS.highlights) CSS.highlights.set("bv-match", new Highlight(hit))
    else {
      const selection = window.getSelection()
      selection.removeAllRanges()
      selection.addRange(hit)
    }
    hit.startContainer.parentElement.scrollIntoView({block: "center"})
  }
  panel.addEventListener("toggle", () => {
    if (panel.matches(":popover-open")) {
      input.focus()
      input.select()
      find(0)
    } else CSS.highlights?.delete("bv-match")
  }, {signal})
  input.addEventListener("input", () => { index = 0; find(0) }, {signal})
  input.addEventListener("keydown", event => {
    if (event.key === "Enter" && !event.isComposing) {
      event.preventDefault()
      find(event.shiftKey ? -1 : 1)
    }
  }, {signal})
  panel.addEventListener("click", event => {
    const btn = event.target.closest("[data-step]")
    if (btn) find(Number(btn.dataset.step))
  }, {signal})
}

export const BlockViewToolbar = {
  mounted() {
    const bar = this.el
    const root = bar.closest("[data-block-view]")
    this.controller = new AbortController()
    const {signal} = this.controller
    const reposition = () => {
      const popover = bar.querySelector(":popover-open")
      if (!popover) return
      const trigger = bar.querySelector('[popovertarget="' + CSS.escape(popover.id) + '"]')
      if (trigger) position(popover, trigger, trigger, false)
      else popover.hidePopover()
    }
    followViewport(reposition, signal)
    bar.addEventListener("toggle", event => {
      if (event.newState === "open") reposition()
    }, {capture: true, signal})
    bar.addEventListener("click", event => {
      event.target.closest(".tools-menu")?.hidePopover()
    }, {signal})
    bar.addEventListener("keydown", event => {
      if (event.target.closest("[popover]") || !["ArrowLeft", "ArrowRight", "Home", "End"].includes(event.key)) return
      const buttons = [...bar.querySelectorAll("button:enabled")].filter(btn => !btn.closest("[popover]") && btn.getClientRects().length)
      let i = buttons.indexOf(event.target) + (event.key === "ArrowLeft" ? -1 : 1)
      if (event.key === "Home") i = 0
      if (event.key === "End") i = buttons.length - 1
      event.preventDefault()
      buttons[(i + buttons.length) % buttons.length]?.focus()
    }, {signal})
    findInDocument(root, bar.querySelector(".tools-find"), signal)
  },
  destroyed() {
    this.controller.abort()
    CSS.highlights?.delete("bv-match")
  },
}
