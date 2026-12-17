const mime = "application/x-blockview+json"
const field = target => target.isContentEditable || target.closest("input,textarea,select")

export function historyHooks() {
  return {
    BlockViewHistory: {
      mounted() {
        const controls = this.el
        const editor_id = controls.dataset.editorId
        const root = document.getElementById(editor_id)
        if (!root) return

        this.listeners = new AbortController()
        this.revision = controls.dataset.revision
        const listen = (name, handler, capture = false) => {
          for (const el of new Set([root, controls])) {
            el.addEventListener(name, event => {
              if (event.defaultPrevented || root.contains(event.target.closest('dialog[open], [role="menu"]'))) return
              if (!controls.contains(event.target) && event.target.closest("[data-block-view]") !== root) return
              handler(event)
            }, {capture, signal: this.listeners.signal})
          }
        }
        const focusRangeControl = () => {
          const row = document.getElementById(editor_id + "-row-" + controls.dataset.activeId)
          row?.querySelector('[data-bv-grip], [phx-click="block_view:select"]')?.focus()
        }
        const send = (event, action, params = {}) => {
          event.preventDefault()
          // LiveView preserves the browser value of the focused field during patches.
          const editing = (action === "undo" || action === "redo") && field(event.target)
          if (editing) event.target.blur()
          this.pushEvent("block_view:" + action, {editor_id, ...params}, () => {
            if (!controls.isConnected) return
            if (editing && event.target.isConnected && document.activeElement === document.body) {
              event.target.focus()
            }
            if (params.extend || action === "select_all") {
              focusRangeControl()
            }
            if ((action === "cut" || action === "delete_selection") && !controls.dataset.activeId) {
              document.getElementById("bv-add-" + editor_id)?.focus()
            }
          })
        }

        listen("click", event => {
          const button = event.target.closest('[phx-click="block_view:select"], [data-bv-grip]')
          if (!event.shiftKey || !button) return
          event.stopPropagation()
          send(event, "select", {id: button.getAttribute("phx-value-id") || button.closest("[data-block-id]")?.dataset.blockId, extend: true})
        }, true)

        listen("keydown", event => {
          if (event.isComposing || event.altKey) return
          const key = event.key.toLowerCase()
          const mod = event.ctrlKey || event.metaKey
          const input = field(event.target)
          if (input && !event.target.closest('form[phx-change="block_view:update"]')) return
          if (mod && key === "z") return send(event, event.shiftKey ? "redo" : "undo")
          if (mod && key === "y") return send(event, "redo")
          if (input) return
          if (mod && key === "a") return send(event, "select_all")
          const id = controls.dataset.activeId
          if (!id || mod) return
          if (key === "delete") return send(event, "delete_selection")
          if (event.shiftKey && (key === "arrowup" || key === "arrowdown")) {
            send(event, "navigate", {id, direction: key.slice(5), extend: true})
          }
        })

        for (const action of ["copy", "cut"]) {
          listen(action, event => {
            const raw = controls.dataset.selection
            if (!raw || field(event.target) || !event.clipboardData || !window.getSelection()?.isCollapsed) return
            const expected = JSON.parse(raw)
            event.clipboardData.setData(mime, raw)
            event.clipboardData.setData("text/plain", expected.blocks.map(b => Array.isArray(b.attrs.content) ? b.attrs.content.map(run => run?.text).join("") : b.attrs.content ?? b.type).join("\n"))
            send(event, action, {expected_json: raw})
          })
        }
        listen("paste", event => {
          if (field(event.target)) return
          const raw = event.clipboardData?.getData(mime)
          if (!raw) return
          send(event, "paste", {data_json: raw})
        })
      },

      updated() {
        const {revision, activeId, editorId} = this.el.dataset
        if (this.revision !== revision && !activeId) document.getElementById("bv-add-" + editorId)?.focus()
        this.revision = revision
      },

      destroyed() {
        this.listeners?.abort()
      },
    },
  }
}
