export function fileTransfer(transfer) {
  const files = transfer?.files
  if (!files?.length) return null
  return files.length === 1 ? {file: files[0]} : {error: "multiple"}
}

export function mediaIntent(type, row) {
  const replace = type === "drop" && row?.blockType === "image"
  return {intent: replace ? "replace" : "insert_after", block_id: row?.blockId ?? null}
}

export const BlockViewMediaPicker = {
  mounted() {
    // Keep announcements out of the document, including block selection and copy.
    this.announcement = document.createElement("div")
    this.announcement.dataset.bvMediaAnnouncement = this.el.id
    this.announcement.setAttribute("role", "status")
    this.announcement.setAttribute("aria-atomic", "true")
    document.body.append(this.announcement)
    this.listeners = new AbortController()
    const {signal} = this.listeners
    const editor = this.editor = this.el.closest("[data-block-view]")
    const listen = (type, action) => editor.addEventListener(type, event => {
      if (event.target.closest("[data-block-view]") === editor) action(event)
    }, {capture: true, signal})

    const open = (intent, opener, file) => {
      if (file) intent.upload_only = true
      if (opener?.hasAttribute("data-bv-library")) intent.library = true
      this.pushEventTo(this.el, "open_media", intent, reply => {
        if (signal.aborted || !reply.ok || reply.request_id !== this.el.dataset.requestId) return
        this.opener = opener
        this.destination = intent.intent === "insert_after" ? null : intent.block_id
        const input = this.el.querySelector("[data-bv-media-input]")
        if (file && input) this.uploadTo(this.el, input.name, [file])
        else (input ?? this.el.querySelector("[data-bv-media-library] input") ?? this.el.querySelector("[data-bv-media-panel]"))?.focus()
      })
    }

    listen("click", event => {
      const drop = event.target.closest(".bv-image-tools.bv-media-drop")
      const trigger = event.target.closest("button") ?? drop?.querySelector("[data-bv-media-action]")
      if (!trigger?.matches("[data-bv-media-action]")) return
      const intent = {
        intent: trigger.dataset.bvMediaAction,
        block_id: trigger.dataset.bvMediaAnchor ?? trigger.closest("[data-block-id]")?.dataset.blockId ?? null,
      }
      if (!drop || trigger.hasAttribute("data-bv-library")) return open(intent, trigger)

      // Native choosers need the original user gesture. Only create a server
      // request once a file is selected, just as for a drop on this block.
      const chooser = document.createElement("input")
      chooser.type = "file"
      chooser.accept = trigger.dataset.accept || "image/*"
      chooser.hidden = true
      this.el.append(chooser)
      const finish = () => {
        const file = chooser.files[0]
        chooser.remove()
        if (signal.aborted || !drop.contains(trigger) || !drop.isConnected) return
        if (file) open(intent, trigger, file)
        else trigger.focus()
      }
      chooser.onchange = chooser.oncancel = finish
      chooser.click()
    })

    for (const type of ["paste", "drop", "dragover"]) {
      listen(type, event => {
        if (event.target.closest("input, textarea, select")) return
        const transfer = event.clipboardData ?? event.dataTransfer
        if (type === "dragover") {
          if (transfer?.types.includes("Files")) event.preventDefault()
          return
        }
        const payload = fileTransfer(transfer)
        if (!payload) return
        event.preventDefault()
        event.stopPropagation()
        if (payload.error) return this.pushEventTo(this.el, "media_error", {})
        const row = event.target.closest("[data-block-type]") ?? editor.querySelector('[data-block-type][aria-current="true"]')
        open(mediaIntent(type, row?.dataset), document.activeElement, payload.file)
      })
    }
  },

  beforeUpdate() {
    this.pending = this.el.dataset.requestId
    this.returnFocus = this.el.contains(document.activeElement)
  },

  updated() {
    if (this.el.dataset.requestId) {
      this.announcement.textContent = ""
      return
    }
    if (!this.pending) return
    if (this.el.hasAttribute("data-bv-media-cancelled")) this.announcement.textContent = "Cancelled."
    if (this.el.hasAttribute("data-bv-media-applied")) {
      // Older server renders include the completion message in the picker.
      this.el.querySelector("[data-bv-media-status]")?.replaceChildren()
      this.announcement.textContent = "Media added."
      const selected = this.destination
        ? this.editor.querySelector(`[data-block-type][data-block-id="${CSS.escape(this.destination)}"]`)
        : this.editor.querySelector('[data-block-type][aria-current="true"]')
      if (selected && !selected.contains(document.activeElement)) {
        selected.tabIndex = -1
        selected.focus()
      }
    } else if (this.returnFocus) {
      const opener = this.opener?.isConnected ? this.opener : this.editor.querySelector('[id^="bv-add-"]')
      opener?.focus()
    }
  },

  destroyed() {
    this.listeners.abort()
    this.announcement.remove()
  },
}
