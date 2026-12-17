# BlockView v0.1 design

An author can open a Phoenix page, edit a heading inline, add and arrange content, and see the result without editor controls. A Phoenix developer can add a custom block in their own application, save the document using their own storage, and render it later without mounting an editor.

## Boundaries

- Root Mix library `:block_view` with public namespace `BlockView`. Start with Phoenix 1.8 and LiveView 1.2 on Elixir 1.20 / OTP 28 as the first tested combination. Expand the support matrix only when verified. No application server, database or CSS framework dependency in the library.
- Check in `vendor/demo` as an ordinary, independently runnable Phoenix project with its own lockfile. Its only dependency on our source is `{:block_view, path: "../.."}`. No umbrella, shared build directories or test-only imports from the package. The demo owns the router, authentication decisions, editor state and save action.
- Use function components and a pure event reducer in the parent LiveView. This gives the host immediate access to the latest accepted document on Save, with no second process or parent/child synchronization. Authorize the event in the host before dispatch. View-only pages render without an event handler.
- Keep escaped plain text, native forms and accessible movement buttons as the baseline. The optional writing layer stores validated text runs. Layouts, interactive components, history controls, uploads and persistence are host choices. Concurrent writes use revision checks with explicit recovery.

## Minimal public contract

Persist a JSON-compatible map with string keys. Editor selection, menus, focus, catalog and errors stay out of the document.

```json
{"version":1,"blocks":[{"id":"a","type":"text","attrs":{"content":"Hello"}}]}
```

**Data and registry.** `BlockView.Document` defines `t()`, `block()`, `empty/0` and `new_id/0`. IDs are unique nonempty DOM-safe strings matching `^[A-Za-z0-9_-]+$`. Generate random IDs on the server and retain them across edits, reorder and reload. `BlockView.Registry.new(%{"text" => MyText})` returns `{:ok, registry}` or `{:error, reason}`. Only trusted host configuration supplies modules. `Registry.fetch(registry, type)` returns `{:ok, module}` or `:error`. Never derive atoms, modules or functions from the document or event payload. `BlockView.builtins/0` returns a map the host can extend before calling `new/1`.

**Blocks.** Implement `@behaviour BlockView.Block` and `use Phoenix.Component`. Required callbacks are `metadata/0` returning `%{label: string}`, `defaults/0` returning string-keyed attributes, `validate(attrs)` returning `{:ok, normalized_attrs}` or `{:error, field_errors}`, and `render(assigns)` returning HEEx. Assigns are `@id` (DOM ID), `@block`, `@editing` and `@editor_id`. Optional `settings/0` returns a list of `%{key: string, label: string, options: [{label, value}]}` for select controls. Content inputs use `attrs[content]` etc. The editor provides the enclosing change form, a hidden editor ID and the block ID via `phx-value-id`. Blocks never nest forms. Settings use a separate form.

**Operations.** `BlockView.Operations.apply(document, command, registry)` returns `{:ok, document}` or `{:error, reason}`. Commands are `{:insert, type, after_id_or_nil}` (nil appends), `{:update, id, attrs_patch}`, `{:duplicate, id}` (insert after source), `{:delete, id}`, `{:move, id, :up | :down}` and `{:reorder, ordered_ids}`. Reject unknown keys, stale targets and non-permutations. Validate merged attributes through the registered block before accepting them. `BlockView.Codec.load(map, registry)` validates the entire v1 document or returns an error without dropping data. The host handles JSON encoding and decoding.

**Events.** `BlockView.Editor.new(id, validated_document, registry)` returns a struct with `id`, `document`, `registry`, `mode` (initially `:view`), `selected_id`, `panel`, `query` and `errors`. `Editor.handle(editor, event, params)` returns an updated struct. Every event has prefix `block_view:` and parameter `editor_id`. Ignore mismatched IDs. Suffixes are `toggle`, `select`, `menu`, `search`, `settings`, `close` and the six operation names. Use `id` for a target, `type` and optional `after_id` for insertion, `attrs` for patches, `direction` for moves, `ids` for reorder and `query` for search. Reject mutations in view mode. Invalid changes retain the last good document and expose errors. A host can dispatch like this after checking write access.

```elixir
def handle_event("block_view:" <> _ = event, params, socket) do
  {:noreply, update(socket, :editor, &BlockView.Editor.handle(&1, event, params))}
end
```

**Rendering.** `<BlockView.editor editor={@editor} />` scopes DOM IDs to the editor and enables editing only for the selected block. `<BlockView.render id="preview" document={@editor.document} registry={@editor.registry} />` renders content only. Both render blocks through the internal renderer with assigns `editor_id`, `block`, `registry`, `editing`. Missing types on display produce an inert placeholder. Loading an unknown type into an editor fails explicitly so a later save cannot silently destroy content.

**Assets.** Ship scoped CSS and an ES module under `priv/static`. Import both through the installed dependency. The demo supplies SortableJS to `blockViewHooks(Sortable)` and merges the returned hooks into LiveSocket. The `BlockViewSortable` hook attaches to a list marked `data-editor-id` and `data-editing`, reads direct children with `data-block-id`, and uses `[data-block-handle]`. Restore the previous DOM order before sending the proposed IDs so LiveView owns the final order even on rejection. The package must remain usable without the hook.

## Optional extensions

- [Transactions](engine.md) record bounded snapshots in the editor. The document alone crosses the save boundary. Layout operations, clipboard paste and rich-text split each commit atomically. The host marks the accepted draft saved.
- The [layout codec](layouts.md) validates IDs across the whole tree, parent and slot rules, and depth. Flat v1 content remains valid. A container with slots requires v2. Storage schema migrations and database revisions are independent of this version.
- [Generated blocks](authoring.md) and manual callbacks share one registry. The [demo catalog](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/catalog.ex) resolves collection names and trusted component overrides before validation. Interactive visitor events are separate from editor mutations.
- [Appearance slots](appearance.md) follow nested lists. The editor root, each sortable list, active writing field and history controls have independent hook mounts. The [client](https://github.com/agoodway/blockview/blob/main/vendor/demo/assets/js/app.js) registers each hook once.
- [Storage](storage.md) supplies optional Ecto integration. The demo owns SQLite, autosave conflict recovery and [temporary uploads](media.md). It keeps the original in-memory editor and preview available without a database.

## Verification

The final editor keeps list attributes in `EditorView` and takes a `sortable` option directly. The demo enables it in `EditorLive`. The path and archive consumers use the same Mix dependency and esbuild alias.

## End-to-end verification

From a clean checkout, run package tests, host LiveView tests and browser tests. Repeat the host smoke test against the unpacked Hex artifact outside the repository. The demo demonstrates one complete edit, save, reload and read-only render cycle including a host-defined callout block, backed by a demo-only, process-local store keyed by document ID (or optional SQLite). A browser reload retains data until the demo server restarts; durable storage remains in the host's domain.
