# Nested page layouts

Open `/layouts` in the demo, or `/layouts/<unique-id>` for an independent page. Select **Edit**, change the morning text, then open the grip and choose **Move to…** to place it in the section footer. Use **Move up** or **Move down** to adjust sibling order. Select a container to see the Add form for each slot, including empty slots. The preview renders the last valid document immediately. Save and reload to check the host's JSON round trip. Demo saves last until the process restarts.

## Enable in a host

```elixir
catalog = Map.merge(BlockView.builtins(), BlockView.Layouts.blocks())
{:ok, registry} = BlockView.Registry.new(catalog)
{:ok, document} = BlockView.Codec.load(decoded, registry)
editor = BlockView.Editor.new("page", document, registry)
```

Use the same registry for editing, storage validation and `<BlockView.render>`. Authorize and forward the usual `block_view:` events. Add the layout stylesheet to the [default assets](open-margin.md#integration).

```js
import "block_view/priv/static/layouts.css"
import { blockViewHooks } from "block_view/priv/static/block_view.mjs"
```

For drag, merge `...blockViewHooks(Sortable)` into LiveSocket hooks and set `sortable={true}`. The factory includes `layoutHooks(Sortable)` from `layouts.mjs`. With a container registry, each list uses BlockViewTreeSortable. Lists share a drag group only within an editor. The hook restores both lists before proposing a move. The server checks the destination again. Native moves and insertion work without Sortable.

## Data and migration

Existing flat documents load and edit as v1. The first container insertion or placement inside a slot promotes the envelope to v2. For explicit conversion use `BlockView.Codec.migrate(decoded, registry)`. It validates the source and preserves IDs, order and normalized attributes. V2 remains v2 after deletions. A registry must declare at least one container to accept v2. A v1 block cannot have a slots field.

```json
{"version":2,"blocks":[
  {"id":"trip","type":"section","attrs":{"padding":"medium","gap":"medium"},
   "slots":{"content":[
     {"id":"intro","type":"text","attrs":{"content":"A day on the coast"}}
   ]}}
]}
```

Only containers accept `"slots"`. An omitted map or omitted declared slot represents an empty list. Slot names are strings and each list is ordered. IDs are unique across the page. Root depth is 1 and the maximum is 8, including leaves. Codec errors wrap child indices in slot names, for example `{:error, {0, {"content", {1, :duplicate_id}}}}`.

| Block | Slots | Settings |
| --- | --- | --- |
| section | content, footer | padding, gap |
| container | content | maximum width, gap |
| columns | columns, only column children | columns, narrow columns, gap |
| column | content, must be under columns | vertical alignment, gap |
| grid | content | columns, narrow columns, gap |
| spacer | none | size, narrow size |

Use each module's `defaults/0` and `settings/0` for accepted values. Narrow settings apply at container widths up to 36rem. Track counts control wrapping and never remove children. The column type is excluded from ordinary content and root insertion. Trusted modules declare slot rules via `slots/0` and optional parent restrictions via `parents/0` as described in `BlockView.Slots`.

## Traversal and commands

`Document.entries/1` walks in preorder, sorting slot names lexically. Each entry has a block, depth, zero-based sibling index, parent destination and an ephemeral Access path to its sibling list. Recompute paths after structural changes. `Document.locate/2` returns an entry, `Document.find/2` returns a block and both return nil for missing IDs.

Pass these commands to `BlockView.Operations.apply/3` with a validated document and its registry. A destination is `:root` or `{parent_id, slot_name}`.

- `{:insert_into, "text", {"trip", "footer"}}` appends in the footer. Existing insert with an anchor inserts a sibling. A nil anchor appends at the root.
- `{:move_to, "intro", {"trip", "footer"}, 0}` places the subtree at final index 0 after removal. Use `:end` to append. Self, descendant, missing, out-of-range and over-depth destinations fail atomically.
- `{:reorder, {"trip", "content"}, ids}` requires an exact permutation of the direct children. The two-element reorder still targets the root.
- Update, delete, duplicate and directional moves resolve IDs at any depth. Duplicate generates new IDs throughout the copied subtree.

## Editor events

Use `block_view:insert_into` with `type`, `parent_id` and `slot`. Use `block_view:move_to` with `id`, `destination` and an optional nonnegative integer `index`. Destination is `root` or `parent_id:slot`. Omit the index to append. Send `editor_id` with both events. These changes participate in [transactions and history](engine.md).

Custom row actions and panels apply recursively, with position and count calculated among siblings. Headless mode also hides placement controls. Leaf forms and container controls are separate so child forms never nest.

## Resizing a two-column layout

The [Northbound demo](http://localhost:4000/layouts/landing) shows a complete page with a block path, an inspector and device previews. Select Columns and drag the separator, or focus it and use the arrow keys. Shift changes the step from one to five percentage points. Escape cancels a drag.

To opt in, replace the `"columns"` entry with `BlockView.Layouts.ResizableColumns` before validating new documents. The extra `"ratio"` attribute holds a string between `"20"` and `"80"` and defaults to `"50"`. Add it to existing columns before switching registries. The handle appears on a selected two-column layout with two child columns when sorting is enabled. Narrow screens use the configured narrow track count. Register `blockViewHooks(Sortable)` and load `layouts.css`.
