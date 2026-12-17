export const Playground = {
  mounted() {
    this.abort = new AbortController()
    const {signal} = this.abort
    this.drawer = matchMedia("(max-width: 72rem)")
    this.mobile = matchMedia("(max-width: 52rem)")
    this.width = "desktop"
    try {
      this.dark = localStorage.getItem("playground-theme") === "dark"
    } catch {
      this.dark = false
    }
    this.drawer.addEventListener("change", () => {
      this.json = !this.drawer.matches && this.page === "sandbox"
      this.sync()
    }, {signal})
    this.mobile.addEventListener("change", () => {
      this.nav = false
      this.sync()
    }, {signal})
    this.el.addEventListener("click", event => {
      const target = event.target
      if (target.closest("#pg-theme")) {
        this.dark = !this.dark
        try {
          localStorage.setItem("playground-theme", this.dark ? "dark" : "light")
        } catch {}
      } else if (target.closest("#pg-nav")) {
        this.nav = !this.nav
        if (this.nav) this.json = false
      } else if (target.closest("#pg-close, #pg-json")) {
        this.json = !this.json
        this.nav = false
        if (!this.json) this.el.querySelector("#pg-json").focus()
      } else if (target.closest("[data-device]")) {
        this.width = target.closest("[data-device]").dataset.device
      } else if (target.closest("#pg-history button")) {
        this.el.querySelector("#pg-history").hidePopover()
      } else if (target.closest("#pg-sidebar a") && this.nav) {
        this.nav = false
        this.el.querySelector("#pg-nav").focus()
      } else {
        return
      }
      this.sync()
      if (target.closest("#pg-nav") && this.nav) this.el.querySelector("#pg-sidebar a").focus()
      if (target.closest("#pg-json") && this.json && this.drawer.matches) this.el.querySelector("#pg-close").focus()
    }, {signal})
    this.el.addEventListener("keydown", event => {
      if (event.key !== "Escape" || event.defaultPrevented || this.el.querySelector(":popover-open, dialog[open]")) return
      if (this.nav) {
        this.nav = false
        this.el.querySelector("#pg-nav").focus()
      } else if (this.json && (this.drawer.matches || event.target.closest("#pg-inspector"))) {
        this.json = false
        this.el.querySelector("#pg-json").focus()
      }
      this.sync()
    }, {signal})
    this.el.addEventListener("pointerdown", event => {
      if (event.target.closest(".pg-top, #pg-inspector, #pg-sidebar")) return
      if (this.nav || (this.json && this.drawer.matches)) {
        this.nav = this.json = false
        this.sync()
      }
    }, {signal})
    this.updated()
  },
  updated() {
    if (this.page !== this.el.dataset.page) {
      this.page = this.el.dataset.page
      this.json = this.page === "sandbox" && !this.drawer.matches
      this.nav = false
    }
    this.sync()
    const current = this.el.querySelector(".pg-picker [aria-current]")
    if (this.current !== current && current) {
      const picker = current.parentElement
      const link = current.getBoundingClientRect()
      const strip = picker.getBoundingClientRect()
      picker.scrollLeft += link.left - strip.left - (strip.width - link.width) / 2
    }
    this.current = current
  },
  sync() {
    const root = this.el
    root.dataset.theme = this.dark ? "dark" : "light"
    const publication = root.querySelector("[data-bv-shell]")
    if (publication) publication.dataset.journalTheme = root.dataset.theme
    root.dataset.width = this.width
    root.dataset.json = String(this.json)
    root.dataset.navigation = String(this.nav)
    root.querySelector("#pg-theme").setAttribute("aria-pressed", String(this.dark))
    root.querySelector("#pg-nav").setAttribute("aria-expanded", String(this.nav))
    root.querySelector("#pg-json")?.setAttribute("aria-expanded", String(this.json))
    for (const button of root.querySelectorAll("[data-device]")) {
      button.setAttribute("aria-pressed", String(button.dataset.device === this.width))
    }
    for (const editor of root.querySelectorAll("[data-bv-theme]")) {
      editor.dataset.bvTheme = root.dataset.theme
    }
    root.querySelector(".pg-workspace, .pg-canvas").inert = this.nav || (this.json && this.drawer.matches)
    root.querySelector("#pg-sidebar").inert = this.json && this.drawer.matches
  },
  destroyed() {
    this.abort.abort()
  },
}

export const Profile = {
  mounted() {
    const output = this.el.querySelector("output")
    this.el.onclick = async event => {
      const button = event.target.closest("button[data-size]")
      if (!button || this.busy) return
      this.busy = true
      this.el.setAttribute("aria-busy", "true")
      output.textContent = "Measuring…"
      const size = button.dataset.size
      const start = performance.now()
      try {
        const reply = await this.pushEvent("profile", {size})
        if (!reply.ok) throw new Error("Invalid sample")
        await new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve)))
        output.textContent = size + " blocks · browser round trip " + (performance.now() - start).toFixed(1) + " ms"
      } catch {
        output.textContent = "Measurement interrupted. Try again."
      } finally {
        this.busy = false
        this.el.removeAttribute("aria-busy")
      }
    }
  },
}

export const CopyJSON = {
  mounted() {
    this.el.onclick = async () => {
      const json = document.getElementById("document-json")
      try {
        await navigator.clipboard.writeText(json.textContent)
        this.el.textContent = "Copied"
      } catch {
        json.focus()
        window.getSelection().selectAllChildren(json)
        this.el.textContent = "Selected for copying"
      }
      clearTimeout(this.timer)
      this.timer = setTimeout(() => { this.el.textContent = "Copy JSON" }, 2000)
    }
  },
  destroyed() {
    clearTimeout(this.timer)
  },
}
