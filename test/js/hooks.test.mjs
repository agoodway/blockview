import assert from "node:assert/strict"
import test from "node:test"
import { blockViewHooks } from "../../priv/static/block_view.mjs"

function fixture(editing = "true") {
  const active = new Set()
  class Sortable {
    constructor(el, options) {
      this.el = el
      this.options = options
      active.add(this)
    }
    option(name, value) {
      this.options[name] = value
    }
    destroy() {
      active.delete(this)
    }
  }

  const a = { dataset: { blockId: "a" } }
  const b = { dataset: { blockId: "b" } }
  const marker = { dataset: {} }
  const el = {
    dataset: { editorId: "first", editing },
    children: [a, marker, b],
    insertBefore(item, reference) {
      this.children.splice(this.children.indexOf(item), 1)
      const index = reference === null ? this.children.length : this.children.indexOf(reference)
      this.children.splice(index, 0, item)
    },
  }
  const events = []
  const hook = {
    ...blockViewHooks(Sortable).BlockViewSortable,
    el,
    pushEvent(event, payload) {
      assert.deepEqual(el.children, [a, marker, b], "LiveView must see the original DOM")
      events.push({ event, payload })
    },
  }
  hook.mounted()
  return { hook, active, events, el, a, b, marker }
}

test("destroy and remount leave one active Sortable on the list", () => {
  const { hook, active, el } = fixture()
  hook.destroyed()
  assert.equal(active.size, 0)
  hook.mounted()
  assert.equal(active.size, 1)
  const [sortable] = active
  assert.equal(sortable.el, el)
  assert.equal(sortable.options.handle, "[data-block-handle]")
  assert.equal(sortable.options.draggable, "[data-block-id]")
})

test("view mode disables dragging on mount and after patches", () => {
  const { hook, active, el } = fixture("false")
  const [sortable] = active
  assert.equal(sortable.options.disabled, true)
  el.dataset.editing = "true"
  hook.updated()
  assert.equal(sortable.options.disabled, false)
  el.dataset.editing = "false"
  hook.updated()
  assert.equal(sortable.options.disabled, true)
})

for (const direction of ["up", "down"]) {
  test(`dragging ${direction} restores DOM before proposing only direct block IDs`, () => {
    const { active, events, el, a, b, marker } = fixture()
    const [sortable] = active
    const up = direction === "up"
    el.children = up ? [b, a, marker] : [marker, b, a]
    sortable.options.onEnd({ item: up ? b : a, oldIndex: up ? 2 : 0, newIndex: up ? 0 : 2 })
    assert.deepEqual(events, [{
      event: "block_view:reorder",
      payload: { editor_id: "first", ids: ["b", "a"] },
    }])
  })
}

test("a cancelled drag produces no event", () => {
  const { active, events, a } = fixture()
  const [sortable] = active
  sortable.options.onEnd({ item: a, oldIndex: 0, newIndex: 0 })
  assert.deepEqual(events, [])
})
