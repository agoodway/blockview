# Editor appearance

Run the demo and open [`/appearance`](http://localhost:4000/appearance). Switch between Light, Dark, Classic, No toolbar and Custom HEEx while editing the same in-memory draft. Reloading resets this example. [AppearanceLive](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/live/appearance_live.ex) uses a text and heading subset of the host catalog and supplies all four slots in the custom style.

The default toolbar opens a blank document directly into a text field with **Start writing**, or into the picker with **Add block**. Hover over a block or focus its grip for block actions. On a phone, tap a block and choose **More actions**. Use `margin={false}` for the classic row buttons.

The toolbar stays at the top while the document scrolls. Set `--bv-toolbar-top` on a container to clear a sticky page header. **Block actions** opens the text insertion and clipboard menu. Each theme switch affects only its own editor. To synchronize the theme with your LiveView, pass `theme={@theme} on_toggle_theme="toggle_theme"` and update the assign in the event handler. The classic layout keeps the toolbar and omits the search and keyboard hooks.

## Toolbar visibility

Both `BlockView.editor` and `BlockView.Writing.editor` show the built-in toolbar only while editing. In view mode, existing documents have an **Edit** button. Blank documents offer **Add block** and **Start writing** when text is available.

- Omit `show_toolbar` for this default. Custom toolbar slots still receive both modes.
- Set `show_toolbar={true}` to keep the toolbar with search and theme controls in view mode.
- Set `show_toolbar={false}` to hide the toolbar, custom toolbar slot and standalone buttons. Provide your own editing and insertion controls. Try **No toolbar** in the appearance demo.

## Replace one control group

Each named slot replaces its own default. The example below keeps the built-in row actions, block picker and settings. The host still authorizes events and dispatches them to `BlockView.Editor.handle/3`.

```heex
<BlockView.editor editor={@editor} theme="dark" label="Article draft">
  <:toolbar :let={bar}>
    <button type="button" phx-click="block_view:toggle" phx-value-editor_id={bar.editor.id}>
      {if bar.editing, do: "Read", else: "Write"}
    </button>
    <button
      :if={bar.editing}
      id={"bv-add-#{bar.editor.id}"}
      type="button"
      aria-expanded={to_string(bar.editor.panel == :menu && is_nil(bar.editor.selected_id))}
      phx-click="block_view:menu"
      phx-value-editor_id={bar.editor.id}
    >
      Append
    </button>
  </:toolbar>
</BlockView.editor>
```

Every `:let` map includes `editor`. Additional keys depend on the slot.

| Slot | When rendered | Additional keys |
| --- | --- | --- |
| `:toolbar` | Before the list in both modes | `editing` (boolean) |
| `:row_actions` | Before each block's content in edit mode | `block`, `label`, `selected`, `first`, `last`, `sortable`, `settings` |
| `:menu` | Inside the open picker section | `entries` (sorted `{type, label}` pairs), `matches` (filtered pairs), `query`, `after_id` and `before_id` (both nil to append), `close` |
| `:settings` | Inside the selected block's settings form | `block`, `settings` (field descriptors), `close` |

- Use `phx-value-editor_id` on buttons and `phx-value-id={row.block["id"]}` for row events. The picker opens with `block_view:menu`. To insert, send `block_view:insert` with `phx-value-type`, `phx-value-after_id={menu.after_id}` and `phx-value-before_id={menu.before_id}`. A custom search form sends `query` and a hidden `editor_id` to `block_view:search`.
- Offer `block_view:settings` when `row.settings != []`. Put fields named `attrs[key]` directly in the slot. BlockView owns the update form, hidden editor ID and block target. Content stays in a separate form.
- Both panels focus their first interactive child. Use `phx-click={panel.close}` on a type="button" close control and `phx-keydown={panel.close} phx-key="Escape"` on each panel control. The command closes the panel and restores focus. Use trigger IDs `bv-add-EDITOR`, `EDITOR-open-menu-BLOCK` and `EDITOR-open-settings-BLOCK`, substituting the editor and block IDs.
- Preserve accessible names, move buttons and visible focus. Keep a drag handle marked `data-block-handle` only when sorting is enabled.

## Themes and headless mode

Import the [Open Margin assets](open-margin.md#integration) once. Both `BlockView.editor` and `BlockView.render` accept `theme="light"` (default) or `theme="dark"`. Override tokens on the specific root after the package stylesheet. This example sets a blue accent for the light editor with ID `draft`.

```css
#draft[data-bv-theme="light"] {
  --bv-accent: #394892;
  --bv-accent-hover: #29376f;
  --bv-wash: #eef0ff;
  --bv-radius: .75rem;
}
```

Use `--bv-ink` and `--bv-muted` for text, `--bv-surface` and `--bv-paper` for backgrounds, `--bv-rule` and `--bv-field-border` for edges, `--bv-on-accent` for primary button text, and `--bv-danger` and `--bv-danger-tint` for errors. Check contrast when overriding colors, including in host blocks with their own backgrounds.

`<BlockView.editor editor={@editor} headless />` omits the theme marker, built-in controls and empty hints. The editor retains its root, list, rows, selected content form, validation alerts and any slots you supply. Provide a toggle or set edit mode from the host. Style the result with `[data-bv-headless]` as in the [journal stylesheet](https://github.com/agoodway/blockview/blob/main/vendor/demo/assets/css/appearance.css). The editor's **View** toggle keeps the authoring appearance. For a standalone preview, use `BlockView.render` with a unique ID. Its own `headless` option removes the package list and row wrappers. See [Publishing themes](publishing-themes.md) for reader classes, named themes and replacement HTML.

## Optional hooks and integration

In classic or headless mode, `root_hook="BlockViewFocus"` mounts on the editor section with `id={@editor.id}`. Register `blockViewHooks(Sortable)` from `block_view/priv/static/block_view.mjs` in LiveSocket. The focus hook restores focus when a move reorders a row or disables its button. Custom move buttons can set `data-bv-move` to the direction. For focus alone, register only `BlockViewFocus` from `blockViewHooks()`.

A custom root hook replaces BlockViewMargin. Compose its lifecycle callbacks with `blockViewHooks().BlockViewMargin` when keeping the default UI. History mounts on its own controls, writing on each active field and sorting on each list. A registry with containers uses `BlockViewTreeSortable` from the same factory. The editor passes custom controls and headless mode to nested lists. Classic controls work without additional JavaScript hooks.
