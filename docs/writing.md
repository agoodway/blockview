# Writing with BlockView

Open `/writing` in the demo. It starts with “Hello” selected for editing. **View** renders the current document. Reload resets this isolated example. The demo also enables rich text in `/editor` and `/two-editors`. The package built-ins use native fields.

## Docked toolbar

Open `/editor` or try a [persistent draft](revision-history.md) at `/persistence?id=notes`. Choose **Edit** or **Start writing**. Select words in a paragraph or heading to enable the inline controls. Use **Alt+F10** to focus them with the keyboard. The heading menu changes the current block. The list, quote and code buttons insert new blocks. On a narrow screen, swipe the toolbar horizontally to reach the remaining controls. Find and dark mode affect only the editor session.

The [default toolbar](../lib/block_view/toolbar.ex) ships with `BlockView.editor` and `BlockView.Writing.editor`. It shows inline formatting for registered writing fields and insertion tools for supported collection blocks. To reuse the writing hook in a custom toolbar, put a single `data-bv-inline` group inside the editor with a unique ID and `phx-update="ignore"`. Give each button `type="button"`, a label, an initial disabled state and a `data-mark` value. The hook owns selection, pressed state and the link and color dialogs. Editors without this group keep their floating toolbar.

## Enable rich text

Merge the writing replacements last for the editors that should support formatting. Use the same registry to load, save and render those documents.

```elixir
blocks = Map.merge(BlockView.builtins(), BlockView.Writing.blocks())
{:ok, registry} = BlockView.Registry.new(blocks)
```

```heex
<BlockView.Writing.editor editor={@editor} sortable={true} />
```

The wrapper supplies a catalog from the registry's labels, type names and optional `:keywords` lists. It delegates to `BlockView.editor/1`. The field hook lives inside the selected block's form, leaving both the root and sortable list hooks available. For display use ordinary `BlockView.render/1`.

```js
import { writingHooks } from "block_view/priv/static/writing.mjs"
import "block_view/priv/static/writing.css"

hooks: { ...blockViewHooks(Sortable), ...writingHooks() }
```

Sortable is optional. Omit its hook and the `sortable` attribute together. Load the [default assets](open-margin.md#integration) as well as the writing stylesheet. The native textarea and heading input remain usable until the hook mounts in a browser supporting `contenteditable="plaintext-only"`. Editing through the native fallback flattens the field to plain text.

## Interaction

- Press **/** in an empty field to transform it, or after trailing whitespace to insert a new block below. Type to filter. Use Up/Down, Enter or click, Escape to cancel and **//** for a literal slash.
- **Enter** splits at the caret and discards selected text. **Shift+Enter** inserts a newline. **Backspace** on an empty field removes the block. Up at the start and Down at the end navigate between blocks.
- Type a prefix alone and press Space. One to six `#` characters set a heading level. `---` makes a divider. Additional shortcuts only activate for registered types. These are `>` (quote), `-` or `*` (bullet_list), `1.` (numbered_list), `[]` or `[ ]` (todo) and three backticks (code).
- Select text for the toolbar. **Alt+F10** focuses it, Left/Right move between buttons and Escape returns to the text. Ctrl or Cmd with B, I, U, E or Shift+X toggles bold, italic, underline, code or strikethrough. Ctrl or Cmd with K edits the link. The color panel lets you choose foreground and highlight separately. Apply commits both in one update. Escape discards the draft and restores the selection.
- With Open Margin, the toolbar also converts paragraphs and headings while keeping the selected block’s text and marks. On small screens, a separate strip above the keyboard offers block actions when the caret is collapsed. The slash picker shows recent choices within the active editor.
- Copy and cut write `text/plain` and `application/x-block-view-inline+json`. Paste uses the optional marks only if the text matches and the marks are recognized. External text, including line breaks, stays in the current field. HTML is ignored. The engine owns whole-block clipboard operations outside the field. Its document listeners should skip handled events, native controls and contenteditable targets.

## Storage and selection

Unformatted `attrs.content` remains a string. A formatted value is a list of nonempty text runs, for example

```json
[{"text":"One","marks":["strong","em"]},{"text":" two","marks":[]}]
```

Each run accepts `strong`, `em`, `u`, `code` and `s` once each, plus either `sup` or `sub` and one value per property. The toolbar uses `link` and `color` for the two property dialogs. Writing paragraphs can also store an optional `alignment` of `left`, `center`, `right` or `justify`. Existing paragraphs without this key keep their original shape. Headings support left, center and right.

| Property | Example | Allowed values |
| --- | --- | --- |
| Link | `link:https://example.org/kalsoy` | HTTPS with a host, no credentials and up to 2,048 characters |
| Text color | `color:pine` | `pine`, `cobalt`, `plum`, `brick`, `ochre` |
| Highlight | `highlight:ochre` | Same palette as text color |

The server limits runs to 10,000, validates flattened content and settings with the built-in validator, and renders escaped HEEx with allowlisted tags. The named colors map to separate light and dark values in `writing.css`. Use `BlockView.Writing.plain/1` to export text. The original plain registry rejects formatted values.

LiveView patches the field's data attributes while the hook maintains the editable DOM. It tracks the two selection endpoints in UTF-16 units across text nodes. Earlier echoes cannot overwrite pending input. During IME composition the browser owns preedit text. Commit sends the final edit and cancellation permits a deferred server value to render. Replacing a block unmounts its field. There is no cross-block text selection or collaborative conflict resolution.

## Engine integration

Dispatch the same events to `Editor.handle/3` as in the native editor. For writing blocks the transaction engine uses `Writing.split_content/3` to recover marks from the validated document and reject stale text fragments. History remounts the selected form on undo and redo. The demo uses this configuration on both `/writing` and `/persistence`, with the latter also supporting nested editing and SQLite autosave.

In the combined catalog, list shortcuts use the `list` block with the appropriate style and todo shortcuts use `checklist`. The slash picker respects slot restrictions.
