import assert from "node:assert/strict"
import test from "node:test"
import { blockViewHooks } from "../../priv/static/block_view.mjs"

test("tree sorting scopes allowed drops and restores both lists before dispatch", () => {
  let sortable
  class Sortable {
    constructor(el, options) { sortable = this; this.options = options }
    option(key, value) { this.options[key] = value }
    destroy() { this.destroyed = true }
  }

  const item = { dataset: { blockId: "a", blockType: "text" }, contains: () => false }
  const sibling = { dataset: { blockId: "b" } }
  const to = {
    children: [item],
    dataset: { editorId: "page", parentId: "section", slot: "footer", allowedTypes: '["text"]' },
  }
  const el = {
    dataset: { editorId: "page", editing: "true" },
    children: [sibling],
    insertBefore(child, ref) {
      assert.equal(ref, sibling)
      assert.equal(to.children.pop(), child)
      this.children.unshift(child)
    },
  }
  const events = []
  const hook = {
    ...blockViewHooks(Sortable).BlockViewTreeSortable, el,
    pushEvent(name, params) {
      assert.deepEqual(el.children, [item, sibling])
      assert.deepEqual(to.children, [])
      events.push([name, params])
    },
  }
  hook.mounted()
  const { group, onEnd } = sortable.options
  assert.equal(group.put({el: to}, {el}, item), true)
  assert.equal(group.put({el: to}, {el: {dataset: {editorId: "other"}}}, item), false)
  assert.equal(group.put({el: to}, {el}, {...item, contains: () => true}), false)
  assert.equal(group.put({el: to}, {el}, {...item, dataset: {blockType: "column"}}), false)
  onEnd({item, to, oldIndex: 0, newIndex: 0})
  assert.deepEqual(events, [["block_view:move_to", {
    editor_id: "page", id: "a", destination: "section:footer", index: 0,
  }]])
  el.dataset.editing = "false"
  hook.updated()
  assert.equal(sortable.options.disabled, true)
  hook.destroyed()
  assert.equal(sortable.destroyed, true)
})
