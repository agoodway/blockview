# Host-owned persistence

The editor and `BlockView.Storage` work without a repo. The optional Ecto modules compile when the consumer includes Ecto. The SQLite adapter, schema, migration, authorization and LiveView belong to `vendor/demo`. The ordinary `/editor` route keeps using its in-memory store.

## Run the example

From the repository root, with the same Elixir and Node tooling as the demo, run

```sh
cd vendor/demo
npm ci --prefix assets
mix setup
BLOCK_VIEW_SQLITE=1 mix phx.server
```

Visit [the SQLite editor](http://localhost:4000/persistence?id=notes). The demo migrates `vendor/demo/tmp/persistence.sqlite3` on startup. That local file survives restarts. To use a separate development database, set `BLOCK_VIEW_DEMO_DB` to an absolute path. Without the SQLite flag the demo starts no repo. ExUnit automatically uses a separate file per VM.

See [revision history and publishing](revision-history.md) before upgrading an existing database. Stop old writers and back up the file first. Saves and restores create snapshots. Only an explicit publish changes which version appears at [the public URL](http://localhost:4000/published/notes).

Edit a block and wait for **Saved** or use **Save now** before closing the page. Open the same URL in two tabs, then save a different change in each. The first writer advances the revision. The second keeps its local draft and pauses autosave. Use **Save my copy** to open the draft under a new ID, including drafts larger than 1 MiB. For smaller drafts you can also use **Export draft**, copy the JSON, then **Discard draft and reload** to see the winning edit. Import the copy under a different ID to keep both. There is no automatic merge. A disconnect before saving can lose unsaved changes.

This local demo grants edit access by default and honors the host session's `"can_edit"` flag. Production hosts must authorize the document ID, events, writes and subscriptions. The demo broadcasts full documents on `"page:" <> slug`, including unsaved changes.

## Use a versioned document

Keep these numbers independent.

* The document's `"version"` is owned by BlockView.Codec. Flat v1 maps keep their original shape.
* The host's `"schema_version"` identifies the block and application schema. `Storage.dump/3` wraps a current document as `%{"schema_version" => 2, "document" => document}` when configured for schema 2.
* The row's `revision` is a concurrency token supplied by the server. It stays outside JSON. The demo reserves 0 for a new record. A primary key protects concurrent creates, and updates check the expected revision in the write itself.
* The row's `draft_number` counts saved snapshots. Publishing or unpublishing changes the lock and `published_number` without adding a snapshot.

For example, a host can rename a legacy block and then migrate its attributes.

```elixir
alias BlockView.Storage

rename = fn doc ->
  blocks = Enum.map(doc["blocks"], fn
    %{"type" => "paragraph"} = block -> %{block | "type" => "text"}
    block -> block
  end)

  {:ok, %{doc | "blocks" => blocks}}
end

text = fn
  %{"body" => value} = attrs when map_size(attrs) == 1 -> {:ok, %{"content" => value}}
  attrs -> {:ok, attrs}
end

opts = [schema_version: 2, migrations: %{1 => %{document: rename, blocks: %{"text" => text}}}]
registry = BlockView.builtins()
{:ok, doc} = Storage.import_json(~s({"version":1,"blocks":[]}), registry, opts)
{:ok, bytes} = Storage.export_json(doc, registry, opts)
{:ok, ^doc} = Storage.import_json(bytes, registry, opts)
```

Use `Storage.load/3` and `dump/3` for decoded maps. Bare documents start at host schema 1. Each step advances one version, first applying the optional document callback and then the configured attribute callbacks, including children in named slots. Provide an explicit empty step `%{}` for a no-op. Only trusted host code supplies callbacks. Treat their inputs as untrusted and keep callbacks pure. Missing steps, future schemas, callback failures and final Codec failures reject the load. Reading never writes back. The next successful changed save stores the upgraded envelope. Layouts owns v1 to v2 conversion and nested validation.

JSON import accepts one value, rejects duplicate keys and limits nesting to 64 containers. JSON import and export default to 1 MiB, adjustable via `:max_bytes`. Also bound request sizes in the host. Export includes the last accepted document only. Invalid imports leave the session untouched. A successful import replaces the editor, clears selection/history and retains the expected revision and any conflict.

## Connect a host

1. Load and validate the document. Pass `Editor.new(id, document, registry)` and the server revision to `BlockView.Storage.Session.new/3`. Render `session.editor`. Set `autosave: 750` in milliseconds or `autosave: false` for manual saves.
2. Forward authorized editor events to `Session.handle/3`. For imports use `Session.import_json/3` with the same options used for storage. Keep the old session on error.
3. Supply a writer `fn document, expected_revision -> ... end` to `Session.save/2` and route `{:timeout, ref, :block_view_save}` messages to `Session.timeout(session, ref, writer)`. Store the returned session. Old timer references are ignored. Cancel the previous session with `Session.cancel/1` when switching documents.
4. Validate at the write boundary and atomically check the revision. Return `{:ok, new_revision}`, `{:error, :stale}` or `{:error, reason}`. Errors preserve the draft. Stale writes stay blocked until a fresh session is loaded. Other failures allow retry.
5. Pass `notify: fn event -> ... end` for synchronous `{:change, document, revision}` and `{:save, document, new_revision}` events. Only accepted document changes and successful writes notify. Keep the callback quick and non-raising.

For Ecto, add `{:ecto, "~> 3.13"}` or a compatible SQL adapter to the host and migrate a non-null `:map` column. Use an external function capture for runtime catalog or migration configuration.

```elixir
field :document, BlockView.Storage.Type,
  registry: &Demo.Catalog.writing_registry/0,
  storage: &Demo.Persistence.Page.storage/0
```

Use ordinary `Ecto.Changeset.cast/3` and `validate_required/2` with current decoded documents. The type validates cast and dump, and migrates on load. Embedded schema fields use the same versioned envelope and migration callbacks. Migrate stored documents before removing a block type or tightening its validator. One unreadable typed row can raise on Repo load, including queries that return multiple documents. Handle it without substituting an empty document. For a plain `:map` column, pipe a changeset through `BlockView.Storage.Changeset.validate_document(:document, registry)` to validate and normalize a changed document. That helper leaves envelope handling to the host.

## Integration and checks

The SQLite LiveView and Ecto type use `Demo.Catalog.writing_registry/0` for both native strings and marked runs. Session compares both edited and imported drafts with the persisted baseline. The package composition tests cover nested migrations and the Chromium suite exercises nested formatted edits across save and reload.

With the server stopped and the environment above, run from the root

```sh
mix deps.get --check-locked
mix test --warnings-as-errors
cd vendor/demo
mix test --warnings-as-errors
cd assets
BLOCK_VIEW_DEMO_DB="$(mktemp -d)/browser.sqlite3" BLOCK_VIEW_SQLITE=1 npx --no-install playwright test
```
