# Editor transactions and shortcuts

The host owns one `BlockView.Editor` per document instance. Start with
`Editor.new(id, validated_document, registry)`. Authorize every event before
dispatching it to `Editor.handle/3`. Keep the returned editor even on failure so
the user sees the error. Persist only `editor.document`.

## Wire a LiveView

Keep the existing `block_view:` dispatch and each editor's unique DOM ID.
The [default assets](open-margin.md#integration) register the toolbar and history
hooks through `blockViewHooks()`. The editor includes undo, redo, block selection
and clipboard actions in its toolbar. Remove any separate history controls
when adopting this default.

```heex
<BlockView.editor editor={@editor} sortable={true} />
```

Check `editor.errors == %{}` before saving. After the host confirms a save,
assign `Editor.mark_saved(editor)`. For async saves, ensure the acknowledged
document is still current before doing this. Use `Editor.dirty?(editor)`
for the unsaved indicator. Reinitialize on document replacement.

The demo does this on `/editor/:id` and `/two-editors`. Use **Start writing** on a blank page or **Edit** on an existing page. With two
text blocks, Shift-click the grip on the first. Cut, paste, undo and
redo. Saving sets a baseline that survives undo and redo in this LiveView.

When replacing the toolbar, add `<BlockView.HistoryControls.render editor={@editor} shortcuts={true} />` to the slot or build custom buttons. For custom buttons, spread `{BlockView.HistoryControls.shortcut_attributes(@editor)}` on a group with a unique ID in edit mode. This mounts the same history and clipboard hook. Use one set of shortcuts per editor.

## Atomic changes

```elixir
editor = Editor.transact(editor, [
  {:update, "intro", %{"content" => "First draft"}},
  {:move, "intro", :up}
])
```

In edit mode, commands run in order against the previous result. The return
value is an editor, like `handle/3`. A rejected command discards all staged
changes, including selection and generated IDs, and sets `errors`. Pass
trusted command tuples from host code. Never convert client strings to atoms.
Ordinary commands go through `Operations.apply/3`. Additional tuples are
`{:split, id, before_text, after_text}`, `{:remove_empty, id}`,
`{:transform, id, type, attrs}` and `{:paste, document, after_id_or_nil}`.
Clipboard insertion uses a single splice with full Codec validation.

A changed batch creates one undo step. Up to 100 steps retain document and
selection snapshots. Consecutive content-only string or formatted run updates to the same ID
within 750 ms coalesce. Explicit transactions, selection changes and saves
separate typing groups. Invalid changes and unchanged documents preserve redo.

The docked toolbar sends `format: true` with a content update to keep the formatting action in its own undo step. An `insert` event may include initial `attrs` alongside `type` and optional `after_id`. The editor validates the insert and attributes together.
Undo and redo close panels and restore selection. Dirty state compares the
accepted document to the last saved document, independent of history eviction.
History, clipboard and save baseline live only in the editor process.

## Event contract

Use the `block_view:` prefix, string keys and `editor_id` on every event.
`selected_id` is the active form. `selected_ids` contains selected IDs in
document order. Only the active row renders a form.

| Suffix | Additional parameters and effect |
| --- | --- |
| `undo`, `redo` | Restore one change, or do nothing at the boundary. |
| `select` | Send `id`, optionally with boolean `extend: true` for an anchored range. Alternatively send nonempty unique `ids` with the active ID last. |
| `select_all`, `delete_selection` | Select all rows or atomically remove selected subtrees. |
| `navigate` | Send `id`, `direction` of `up` or `down`, and optionally `extend: true`. Stops at the edge. |
| `split` | Send `id`, `before` and `after` as complete strings. Keep the text or heading on the left and focus a new text block on the right. |
| `remove_empty` | Send `id` of empty text or heading. Select the preceding row, falling back to the following row. |
| `transform` | Send `id`, registered `type` and `attrs`. Keep the ID, carry compatible keys over defaults and apply the patch. Containers with slots are rejected. |
| `copy`, `cut` | Use the server selection or pass an explicit row `id` to select and act on that block in one event. Optional `expected` must match `Editor.selection(editor)`, preventing stale native cuts. |
| `paste` | Optional `data` is a decoded document, defaulting to this editor's clipboard. Optional `after_id` defaults to the last selected root. Explicit null appends. |

The hook handles Ctrl/Cmd+Z, Shift+Ctrl/Cmd+Z and Ctrl/Cmd+Y. Outside text
fields, Ctrl/Cmd+A selects blocks, Shift+Up/Down extends the range and Delete
removes it. Native copy and cut write plain text and `application/x-blockview+json`.
Only the latter is consumed as blocks. The hook sends the original JSON in
`expected_json` on copy or cut and `data_json` on paste. Server-side decoding
preserves integer precision. Hosts can still send decoded `expected` and `data` maps.
Browsers that strip custom formats can
use the local clipboard buttons. Text fields retain their native clipboard and
selection. With shortcuts enabled, selected block data is sent to the browser
in an escaped attribute. Only expose attributes the author may read and copy.

Clipboard documents are validated against the destination registry before
regenerating every structural ID. The entire candidate document must pass
`Codec.load/2` before commit. Keep custom block validators strict and render
strings with HEEx escaping.

## Nested blocks and initial values

Use `{:insert, type, after_id, attrs}` in a transaction to insert and initialize a new block in one undo step. The [upload adapter](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/media.ex) uses this command before committing the bytes to the host store.

Selection follows preorder with lexically sorted slot names. Copying a container includes its descendants once. Paste validates each subtree before generating IDs, then validates the resulting document including placement and depth. A copied column needs a destination inside columns. A pasted subtree with slots promotes a v1 draft to v2. Undo restores the prior envelope and selection together.

Register the [writing hooks](writing.md) alongside history. Inline clipboard gestures belong to the focused field. Use block actions to transfer whole subtrees.
