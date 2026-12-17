import { BlockViewMediaPicker } from "./media_picker.mjs"
import { BlockViewToolbar } from "./toolbar.mjs"
import { historyHooks } from "./history.mjs"
import { layoutHooks } from "./layouts.mjs"
import { marginHooks } from "./margin_controls.mjs"
import { mediaHooks } from "./open_media.mjs"

export function blockViewHooks(Sortable) {
  return {
    BlockViewFocus: {
      beforeUpdate() {
        const active = document.activeElement
        this.move = this.el.contains(active) && active.matches("[data-bv-move]") ? active : null
      },

      updated() {
        // Patching a moved row or disabling a boundary button can drop focus.
        const move = this.move
        this.move = null
        if (!move || !this.el.contains(move) || document.activeElement !== document.body) return

        if (move.disabled) {
          move.closest("[data-block-id]")?.querySelector("button:enabled")?.focus()
        } else {
          move.focus()
        }
      },
    },

    BlockViewToolbar,
    BlockViewMediaPicker,
    ...historyHooks(),
    ...marginHooks(),
    ...mediaHooks(),
    ...layoutHooks(Sortable),
    BlockViewSortable: {
      mounted() {
        const list = this.el
        this.sortable = new Sortable(list, {
          handle: "[data-block-handle]",
          draggable: "[data-block-id]",
          disabled: list.dataset.editing !== "true",
          ghostClass: "bv-ghost",
          onEnd: ({ item, oldIndex, newIndex }) => {
            if (oldIndex === newIndex) return

            const children = Array.from(list.children)
            const ids = children
              .map(child => child.dataset.blockId)
              .filter(id => id !== undefined)

            // Undo Sortable's move so LiveView patches the same DOM even on rejection.
            const siblings = children.filter(child => child !== item)
            list.insertBefore(item, siblings[oldIndex] ?? null)

            if (list.dataset.editing === "true") {
              this.pushEvent("block_view:reorder", { editor_id: list.dataset.editorId, ids })
            }
          },
        })
      },

      updated() {
        this.sortable.option("disabled", this.el.dataset.editing !== "true")
      },

      destroyed() {
        this.sortable.destroy()
      },
    },
  }
}
