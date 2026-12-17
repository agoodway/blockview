import {confirmAction} from "block_view/priv/static/confirmation.mjs"

export const RevisionConfirm = {
  mounted() {
    this.confirm = async event => {
      const button = event.target.closest("button[data-confirm][phx-click]")
      if (!button || button.disabled) return
      event.preventDefault()
      event.stopPropagation()
      const action = button.getAttribute("phx-click")
      const revision = button.getAttribute("phx-value-revision")
      const number = button.getAttribute("phx-value-number")
      const prompt = action === "restore_version" ? {
        title: `Restore version ${number}?`,
        detail: "This creates a new draft. Your saved versions and the live page stay unchanged.",
        action: "Restore",
        restore: true,
      } : {
        title: "Unpublish this page?",
        detail: "Readers will lose access to the page. Your draft and saved versions will stay available.",
        action: "Unpublish",
      }
      if (await confirmAction(this.el.querySelector(".bv-confirm"), prompt) && this.el.isConnected) {
        this.pushEvent(action, {revision, number})
      }
    }
    this.el.addEventListener("click", this.confirm)
  },
  destroyed() { this.el.removeEventListener("click", this.confirm) },
}
