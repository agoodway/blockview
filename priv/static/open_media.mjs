const widths = ["small", "medium", "large"]

function sourceDialog(root, commit, signal) {
  let pending
  const cancel = () => {
    if (pending) pending.onload = pending.onerror = null
    pending = null
  }
  signal.addEventListener("abort", cancel)

  function loadImageBeforeCommit(dialog) {
    const input = dialog.querySelector("input")
    const button = dialog.querySelector("[data-media-apply]")
    const error = dialog.querySelector("[role=alert]")
    const url = input.value.trim()
    function fail(message) {
      error.textContent = message
      input.setAttribute("aria-invalid", "true")
      button.disabled = false
      input.focus()
    }
    if (button.disabled) return
    const local = root.closest("[data-bv-local-image]")?.dataset.bvLocalImage
    if ((!local || url !== local) && !/^https:\/\/[^/\s?#]+/i.test(url)) {
      return fail("Enter an HTTPS image URL.")
    }
    button.disabled = true
    error.textContent = "Checking image…"
    pending = new Image()
    pending.onload = () => {
      cancel()
      if (!dialog.open || !dialog.isConnected) return
      dialog.close()
      commit(url)
    }
    pending.onerror = () => {
      cancel()
      fail("Could not load this image. Check the address and try again.")
    }
    pending.src = url
  }

  root.addEventListener("click", event => {
    const dialog = root.querySelector(".bv-media-dialog")
    if (event.target.closest("[data-media-url]")) {
      dialog.querySelector("input").value = ""
      dialog.showModal()
    }
    if (event.target.closest("[data-media-cancel]")) dialog.close()
    if (event.target.closest("[data-media-apply]")) loadImageBeforeCommit(dialog)
  }, {signal})
  root.addEventListener("keydown", event => {
    if (!event.target.closest(".bv-media-dialog")) return
    event.stopPropagation()
    if (event.key === "Enter" && event.target.matches("input") && !event.isComposing) {
      event.preventDefault()
      loadImageBeforeCommit(event.target.closest(".bv-media-dialog"))
    }
  }, {signal})
  function clear(event) {
    const dialog = event.target.closest(".bv-media-dialog")
    if (!dialog) return
    event.stopPropagation()
    cancel()
    dialog.querySelector("input").removeAttribute("aria-invalid")
    dialog.querySelector("[role=alert]").textContent = ""
    dialog.querySelector("[data-media-apply]").disabled = false
  }
  root.addEventListener("input", clear, {signal})
  root.addEventListener("change", event => {
    if (event.target.closest(".bv-media-dialog")) event.stopPropagation()
  }, {signal})
  root.addEventListener("close", clear, {signal, capture: true})
}

function resize(root, update, signal) {
  let drag
  const direction = handle => handle.dataset.resize === "left" ? -1 : 1
  const clamp = index => Math.max(0, Math.min(2, index))
  root.addEventListener("pointerdown", event => {
    const handle = event.target.closest("[data-resize]")
    if (!handle || event.button !== 0 || drag) return
    event.preventDefault()
    event.stopPropagation()
    const figure = handle.closest("figure")
    handle.setPointerCapture(event.pointerId)
    handle.focus({preventScroll: true})
    const start = widths.indexOf(figure.dataset.size)
    drag = {figure, handle, start, index: start, x: event.clientX, id: event.pointerId}
  }, {signal})
  root.addEventListener("pointermove", event => {
    if (!drag || drag.id !== event.pointerId) return
    const dx = (event.clientX - drag.x) * direction(drag.handle)
    const step = root.clientWidth / (drag.figure.dataset.alignment === "center" ? 8 : 4)
    drag.index = clamp(drag.start + Math.round(dx / step))
    drag.figure.style.width = (50 + drag.index * 25) + "%"
  }, {signal})
  function finish(commit) {
    const {figure, handle, id, start, index} = drag
    drag = null
    figure.style.removeProperty("width")
    if (handle.hasPointerCapture(id)) handle.releasePointerCapture(id)
    if (commit && index !== start) update("size", widths[index])
  }
  for (const name of ["pointerup", "pointercancel", "lostpointercapture"]) {
    root.addEventListener(name, event => {
      if (drag?.id === event.pointerId) finish(name === "pointerup")
    }, {signal})
  }
  root.addEventListener("keydown", event => {
    const handle = event.target.closest("[data-resize]")
    if (!handle) return
    const start = widths.indexOf(handle.closest("figure").dataset.size)
    const step = direction(handle)
    const index = {ArrowLeft: start - step, ArrowRight: start + step, Home: 0, End: 2}[event.key]
    if (index === undefined && !(drag && event.key === "Escape")) return
    event.preventDefault()
    event.stopPropagation()
    if (drag) finish(false)
    else if (clamp(index) !== start) update("size", widths[clamp(index)])
  }, {signal})
}

const BVImage = {
  mounted() {
    const root = this.el
    if (!root.closest("[data-bv]") && !root.querySelector("[data-bv-media-action]")) return
    this.listeners = new AbortController()
    const {signal} = this.listeners
    const update = (key, value) => this.pushEvent("block_view:update", {
      editor_id: root.dataset.editor,
      id: root.dataset.id,
      attrs: key === "url" && root.hasAttribute("data-asset-id")
        ? {url: value, asset_id: null}
        : {[key]: value},
    })
    sourceDialog(root, url => update("url", url), signal)
    resize(root, update, signal)
    root.addEventListener("click", event => {
      if (event.target.closest("[data-media-remove]")) update("url", "")
    }, {signal})
    for (const name of ["input", "change"]) {
      root.addEventListener(name, event => {
        const key = event.target.dataset.setting
        if (!key) return
        event.stopPropagation()
        if (name === "change") update(key, event.target.value)
      }, {signal})
    }
    this.updated()
  },
  updated() {
    if (!this.listeners) return
    const source = this.el.querySelector(".bv-image-source")
    source.hidden = true
    source.querySelector("input").disabled = true
    this.el.querySelectorAll(".bv-image-tools, [data-resize]").forEach(el => el.hidden = false)
  },
  destroyed() { this.listeners?.abort() }
}

const BVUpload = {
  mounted() {
    this.listeners = new AbortController()
    const {signal} = this.listeners
    sourceDialog(this.el, url => this.pushEvent("insert_url", {url}), signal)
    const sheet = this.el.closest(".bv-upload-sheet")
    const phone = matchMedia("(max-width: 600px)")
    this.syncSheet = () => {
      const modal = phone.matches && this.el.dataset.active === "true"
      if (modal === sheet.matches(":modal")) return
      sheet.close()
      if (modal) sheet.showModal()
      else sheet.show()
    }
    sheet.addEventListener("cancel", event => {
      if (event.target !== sheet) return
      event.preventDefault()
      this.pushEvent("cancel", {})
    }, {signal})
    phone.addEventListener("change", this.syncSheet, {signal})
    this.syncSheet()
    this.el.addEventListener("input", event => {
      if (event.target.type === "file" && event.target.files.length) this.file = event.target.files[0]
    }, {signal})
    this.el.addEventListener("click", event => {
      if (!event.target.closest("[data-retry]") || !this.file) return
      const file = this.file
      this.upload("media", [new File([file], file.name, {type: file.type})])
    }, {signal})
  },
  updated() {
    this.syncSheet()
    const retry = this.el.querySelector("[data-retry]")
    if (retry && this.file) retry.hidden = false
    if (!retry && !this.el.querySelector(".bv-upload-entry")) this.file = null
  },
  destroyed() { this.listeners.abort() }
}

// Public readers have no picker hook. Listen for managed previews that fail
// after URL resolution, including resources fetched before LiveView connects.
function previewState({target}) {
  if (!target.hasAttribute?.("data-bv-preview")) return
  const fallback = target.nextElementSibling
  if (!fallback?.hasAttribute("data-bv-unavailable")) return
  const failed = target.tagName === "IMG" ? target.complete && !target.naturalWidth : !!target.error
  target.hidden = failed
  fallback.hidden = !failed
}

function refreshPreviews() {
  document.querySelectorAll("[data-bv-preview]").forEach(target => previewState({target}))
}

export function mediaHooks() {
  if (typeof document !== "undefined") {
    for (const event of ["error", "load", "loadedmetadata"]) {
      document.addEventListener(event, previewState, true)
    }
    window.addEventListener("phx:page-loading-stop", refreshPreviews)
    refreshPreviews()
  }
  return {BVImage, BVUpload}
}
