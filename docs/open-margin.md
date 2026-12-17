# Open Margin

Visit [Journal](http://localhost:4000/journal) to edit a sample issue. Click a title or paragraph to write. Select words to format them, or type `/` in an empty paragraph to insert a block. The plus inserts after a block. The grip opens actions, including settings, conversion, duplication, movement and deletion. On a phone, tap a block for the action strip. The toolbar offers Undo, Redo and dark mode. The document menu offers a new draft, responsive preview and shortcuts.

The sample URL identifies a draft. Save the URL to return to it during the current demo server session. Edits autosave after 600 ms of inactivity. Correct validation errors before saving, previewing, copying a conflicted draft or starting a new document. A competing edit in another tab offers **Save my copy** and a link to the newer version. Restarting the demo clears this in-memory store. See [Storage](storage.md) for a durable host adapter.

## Integration

Open Margin is the default for `BlockView.editor`, `BlockView.Writing.editor` and `BlockView.render`. Existing hosts should update their assets as shown below or set `margin={false}` on the editor and reader to keep the classic interface. Compare the two styles in [Appearance](http://localhost:4000/appearance).

Use the same registry for loading, editing and preview. Merge in the [writing components](writing.md) for the rich text experience. Existing native form blocks also work. The stock toolbar remains available unless the host supplies a toolbar slot.

```heex
<BlockView.editor editor={@editor} theme={@theme} sortable={true} />

<BlockView.render
  id="reader"
  document={@editor.document}
  registry={@editor.registry}
  theme={@theme}
/>
```

The `blockViewHooks()` factory includes the BlockViewMargin root hook and image controls. Register it on your LiveSocket. If you override the root hook, compose its lifecycle callbacks with the margin hook. Headless mode turns off the margin controls. For sorting, include the SortableJS integration. Each editor needs a unique ID.

```js
import Sortable from "sortablejs"
import { blockViewHooks } from "block_view/priv/static/block_view.mjs"
import { writingHooks } from "block_view/priv/static/writing.mjs"
import "block_view/priv/static/block_view.css"
import "block_view/priv/static/writing.css"
import "block_view/priv/static/layouts.css"
import "block_view/priv/static/open_margin.css"
import "block_view/priv/static/margin_controls.css"
import "block_view/priv/static/open_media.css"

const hooks = {
  ...blockViewHooks(Sortable), ...writingHooks()
}
```

The default toolbar includes history, clipboard and range shortcuts. Remove any separate `BlockView.HistoryControls.render` when using it. Shift-click a grip to extend a selection. Shift F10 opens actions and Alt Shift ↑ or ↓ moves a block. The menu's Copy and Cut use the current editor's clipboard. Keyboard clipboard events can also transfer validated blocks between editors. Click blank space outside a block or press Escape to finish editing it. Escape returns focus to the block grip. When a panel is open, Escape dismisses a menu or cancels a settings draft. Settings apply in one history step.

The host chooses the publication header, storage and fonts. Override `--bv-font` and `--bv-prose` on an ancestor, or set the palette and dimensions on the editor itself after importing the CSS. The default reading measure is 760px. Wide images can extend another 80px on each side. The gutter contracts with the editor container and switches to touch controls at 600px. Set `theme="dark"` on both editor and reader to use the dark palette.

See [JournalLive](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/live/journal_live.ex), its [template](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/live/journal_live.html.heex) and the [demo client](https://github.com/agoodway/blockview/blob/main/vendor/demo/assets/js/app.js) for the assembled host. The demo includes a sample Kalsoy image and local Inter and Lora fonts. The font licenses ship beside the font files.
