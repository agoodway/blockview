function select(root, index, focus = false) {
  const tabs = root.querySelectorAll('[role="tab"]')
  const panels = root.querySelectorAll('[role="tabpanel"]')
  tabs.forEach((tab, i) => {
    tab.tabIndex = i === index ? 0 : -1
    tab.setAttribute("aria-selected", String(i === index))
    panels[i].hidden = i !== index
  })
  if (focus) tabs[index].focus()
}

export function interactiveHooks() {
  return {
    BlockViewTabs: {
      mounted() {
        this.index = 0
        this.activate = event => {
          const tabs = [...this.el.querySelectorAll('[role="tab"]')]
          const current = tabs.indexOf(event.target)
          if (current < 0) return

          let next = current
          if (event.type === "keydown") {
            if (event.altKey || event.ctrlKey || event.metaKey) return
            switch (event.key) {
              case "ArrowRight": next = (current + 1) % tabs.length; break
              case "ArrowLeft": next = (current + tabs.length - 1) % tabs.length; break
              case "Home": next = 0; break
              case "End": next = tabs.length - 1; break
              default: return
            }
            event.preventDefault()
          }
          this.index = next
          select(this.el, next, true)
        }
        this.el.addEventListener("click", this.activate)
        this.el.addEventListener("keydown", this.activate)
      },
      updated() {
        if (this.index >= this.el.querySelectorAll('[role="tab"]').length) this.index = 0
        select(this.el, this.index)
      },
      destroyed() {
        this.el.removeEventListener("click", this.activate)
        this.el.removeEventListener("keydown", this.activate)
      },
    },
  }
}
