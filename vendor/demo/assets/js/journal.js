export const Journal = {
  mounted() {
    this.events = new AbortController()
    const {signal} = this.events
    const root = this.el
    const menu = () => root.querySelector("#journal-document-menu")
    const shortcuts = root.querySelector("#journal-keys")
    const setTheme = theme => this.pushEvent("theme", {theme})
    try {
      if (localStorage.getItem("journal.theme") === "dark") setTheme("dark")
    } catch { /* Storage can be disabled by the host. */ }

    this.preview = root.dataset.preview
    if (root.dataset.status === "draft") {
      requestAnimationFrame(() => root.querySelector("#journal-row-heading .bv-writing")?.focus())
    }
    root.addEventListener("bv:theme", () => {
      const theme = root.dataset.journalTheme === "light" ? "dark" : "light"
      setTheme(theme)
      try { localStorage.setItem("journal.theme", theme) } catch {}
    }, {signal})
    root.addEventListener("click", event => {
      if (event.target.closest("#journal-document-menu :is(button,a)")) menu()?.hidePopover()
      if (event.target.closest("[data-shortcuts]")) shortcuts.showModal()
    }, {signal})
    document.addEventListener("keydown", event => {
      if (event.isComposing || event.defaultPrevented || root.querySelector("dialog[open]")) return
      const mod = event.ctrlKey || event.metaKey
      if (mod && event.key.toLowerCase() === "s") {
        event.preventDefault()
        this.pushEvent("save", {})
      } else if (mod && event.shiftKey && event.key.toLowerCase() === "p") {
        event.preventDefault()
        this.pushEvent("preview", {})
      } else if (event.key === "Escape" && root.dataset.preview === "true") {
        root.querySelector("#journal-exit")?.click()
      } else if (event.key === "?" && !event.target.closest("textarea,input,select,[contenteditable]")) {
        event.preventDefault()
        menu()?.hidePopover()
        shortcuts.showModal()
      }
    }, {signal})
    window.addEventListener("beforeunload", event => {
      if (["saving", "conflict", "invalid"].includes(root.dataset.status)) {
        event.preventDefault()
        event.returnValue = true
      }
    }, {signal})
  },
  updated() {
    if (this.preview !== this.el.dataset.preview) {
      this.preview = this.el.dataset.preview
      this.el.querySelector("#journal-exit, #journal-preview-trigger")?.focus({preventScroll: true})
    }
  },
  disconnected() { this.el.querySelector("#journal-offline").hidden = false },
  reconnected() { this.el.querySelector("#journal-offline").hidden = true },
  destroyed() { this.events.abort() },
}
