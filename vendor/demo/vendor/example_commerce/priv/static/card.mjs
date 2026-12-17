export function cardHooks() {
  return {
    ExampleCommerceCard: {
      mounted() {
        this.button = this.el.querySelector("[data-copy-price]")
        this.button.onclick = async () => {
          const status = this.el.querySelector('[role="status"]')
          try {
            await navigator.clipboard.writeText(this.el.querySelector("[data-price]").textContent)
            status.textContent = "Price copied"
          } catch {
            status.textContent = "Select the price to copy it"
          }
        }
        this.updated()
      },
      updated() {
        this.button.hidden = !navigator.clipboard?.writeText
      },
    },
  }
}
