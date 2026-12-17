const resize = {
  mounted() {
    const handle = this.el
    const layout = handle.parentElement
    const list = layout.querySelector(":scope > .bv-list")
    const row = layout.closest("[data-block-id]")
    this.listeners = new AbortController()
    const { signal } = this.listeners
    let pointer, initial
    const show = value => {
      const ratio = Math.min(80, Math.max(20, Math.round(value)))
      layout.style.setProperty("--bv-first", ratio + "fr")
      layout.style.setProperty("--bv-second", (100 - ratio) + "fr")
      layout.style.setProperty("--bv-split", ratio + "%")
      handle.setAttribute("aria-valuenow", ratio)
      handle.setAttribute("aria-valuetext", ratio + "%")
    }
    const commit = () => {
      const ratio = handle.getAttribute("aria-valuenow")
      if (ratio !== initial) this.pushEvent("block_view:update", {
        editor_id: list.dataset.editorId, id: row.dataset.blockId, attrs: {ratio},
      })
    }
    const cancel = () => {
      if (pointer == null) return
      pointer = null
      show(Number(initial))
    }
    handle.addEventListener("pointerdown", event => {
      if (pointer != null || event.button !== 0) return
      event.preventDefault()
      event.stopPropagation()
      pointer = event.pointerId
      initial = handle.getAttribute("aria-valuenow")
      handle.setPointerCapture(pointer)
      handle.focus()
    }, {signal})
    handle.addEventListener("pointermove", event => {
      if (event.pointerId !== pointer) return
      const rect = list.getBoundingClientRect()
      const gap = parseFloat(getComputedStyle(list).columnGap) || 0
      show(100 * (event.clientX - rect.left - gap / 2) / (rect.width - gap))
    }, {signal})
    handle.addEventListener("pointerup", event => {
      if (event.pointerId !== pointer) return
      pointer = null
      commit()
    }, {signal})
    handle.addEventListener("lostpointercapture", cancel, {signal})
    handle.addEventListener("keydown", event => {
      if (event.isComposing) return
      if (event.key === "Escape" && pointer != null) {
        event.stopPropagation()
        cancel()
      }
      if (pointer != null || !["ArrowLeft", "ArrowRight"].includes(event.key)) return
      event.preventDefault()
      event.stopPropagation()
      initial = handle.getAttribute("aria-valuenow")
      show(Number(initial) + (event.key === "ArrowLeft" ? -1 : 1) * (event.shiftKey ? 5 : 1))
      commit()
    }, {signal})
  },

  destroyed() { this.listeners.abort() },
}

function editorKeys(hook, list, signal) {
  list.addEventListener("keydown", event => {
    if (event.defaultPrevented || event.isComposing || list.dataset.editing !== "true") return
    const row = event.target.closest("[data-block-id]")
    if (!row || !event.altKey || !event.shiftKey || !["ArrowUp", "ArrowDown"].includes(event.key)) return
    event.preventDefault()
    const up = event.key === "ArrowUp"
    if (up ? !row.previousElementSibling : !row.nextElementSibling) return
    hook.pushEvent("block_view:move", {
      id: row.dataset.blockId, editor_id: list.dataset.editorId, direction: up ? "up" : "down",
    }, () => focusRow(row.id))
  }, {signal})
}

function focusRow(id) {
  const row = document.getElementById(id)
  row?.querySelector(":scope > .bv-actions button, :scope > [data-block-handle], :scope > * > button[data-block-handle]")?.focus()
}

function dragFeedback(item, source) {
  const doc = item.ownerDocument
  const listeners = new AbortController()
  const {signal} = listeners
  let target, valid = true
  const feedback = doc.createElement("div")
  feedback.className = "bv-drop-label"
  source.closest("[data-block-view]").append(feedback)
  const track = event => {
    const hit = doc.elementFromPoint(event.clientX, event.clientY)
    const list = hit?.closest(".bv-list[data-editor-id]")
    target?.removeAttribute("data-drop")
    target = list?.dataset.editorId === source.dataset.editorId ? list : null
    valid = !!target && !item.contains(target) &&
      JSON.parse(target.dataset.allowedTypes).includes(item.dataset.blockType)
    target?.setAttribute("data-drop", valid ? "allow" : "deny")
    const parent = target?.closest("[data-block-id]")
    const column = parent?.dataset.blockType === "column"
    const name = column ? "column " + (Array.from(parent.parentElement.children).indexOf(parent) + 1)
      : target?.dataset.slot || "page"
    feedback.textContent = valid ? "Drop " + item.dataset.blockType + " in " + name : "⊘ Cannot drop here"
    feedback.style.left = Math.max(4, Math.min(event.clientX + 12, window.innerWidth - 220)) + "px"
    feedback.style.top = Math.max(4, event.clientY - 48) + "px"
  }
  const cancel = () => {
    valid = false
    doc.dispatchEvent(new PointerEvent("pointerup", {bubbles: true}))
  }
  doc.addEventListener("pointermove", track, {signal, capture: true})
  doc.addEventListener("pointercancel", cancel, {signal, capture: true})
  doc.addEventListener("keydown", event => {
    if (event.key === "Escape" && !event.isComposing) {
      event.stopImmediatePropagation()
      cancel()
    }
  }, {signal, capture: true})
  window.addEventListener("blur", cancel, {signal})
  return to => {
    listeners.abort()
    feedback.remove()
    target?.removeAttribute("data-drop")
    return valid && (!target || target === to)
  }
}

// Sortable's onEnd belongs to the source.
export function layoutHooks(Sortable) {
  return {
    BlockViewResize: resize,
    BlockViewLayoutCanvas: {
      mounted() {
        this.listeners = new AbortController()
        const {signal} = this.listeners
        this.el.addEventListener("click", event => {
          const row = event.target.closest("[data-block-id]")
          if (!row || event.target.closest("button, form, [role=separator]") ||
              !window.getSelection().isCollapsed) return
          event.preventDefault()
          row.querySelector(":scope > .bv-actions button")?.click()
        }, {signal})
        this.el.addEventListener("keydown", event => {
          if (event.key !== "Escape" || event.isComposing) return
          const row = this.el.querySelector("[aria-current=true][data-block-id]")
          if (row) this.pushEvent("dismiss", {}, () => focusRow(row.id))
        }, {signal})
      },
      destroyed() { this.listeners.abort() },
    },
    BlockViewTreeSortable: {
      mounted() {
        const list = this.el
        const editorId = list.dataset.editorId
        this.listeners = new AbortController()
        if (list.addEventListener && !list.dataset.parentId) {
          editorKeys(this, list, this.listeners.signal)
        }
        this.sortable = new Sortable(list, {
          group: {
            name: "block-view:" + editorId,
            put: (to, from, item) =>
              from.el.dataset.editorId === editorId &&
              !item.contains(to.el) &&
              JSON.parse(to.el.dataset.allowedTypes).includes(item.dataset.blockType),
          },
          handle: "[data-block-handle]",
          draggable: ">[data-block-id]",
          disabled: list.dataset.editing !== "true",
          ghostClass: "bv-ghost",
          fallbackOnBody: true,
          forceFallback: true,
          fallbackTolerance: 6,
          onStart: ({item}) => { this.finish = dragFeedback(item, list) },
          swapThreshold: 0.65,
          onMove: ({ dragged, to }, event) => {
            if (dragged.contains(to)) return false
            // Ancestor lists also receive dragover in the gutters between columns.
            const hit = event.target
            if (hit?.closest("[data-editor-id]") !== to) return false
            const row = hit.closest("[data-block-id]")
            if (row?.parentElement === to && row.querySelector("[data-slot]")) {
              return Boolean(hit.closest(".bv-actions"))
            }
            return true
          },
          onEnd: ({ item, to, oldIndex, newIndex }) => {
            const allowed = this.finish?.(to) ?? true
            this.finish = null
            if (to === list && oldIndex === newIndex) return
            const siblings = Array.from(list.children).filter(child => child !== item)
            list.insertBefore(item, siblings[oldIndex] ?? null)
            if (!allowed || list.dataset.editing !== "true" || to.dataset.editorId !== editorId) return

            const { parentId, slot } = to.dataset
            this.pushEvent("block_view:move_to", {
              editor_id: editorId,
              id: item.dataset.blockId,
              destination: parentId ? parentId + ":" + slot : "root",
              index: newIndex,
            }, () => focusRow(item.id))
          },
        })
      },

      updated() {
        this.sortable.option("disabled", this.el.dataset.editing !== "true")
      },

      destroyed() {
        this.listeners.abort()
        this.finish?.()
        this.sortable.destroy()
      },
    },
  }
}
