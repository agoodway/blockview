# Revision history and publishing

A save changes the author's draft. **Publish version N** makes that saved version public. Later edits, imports and restores stay private to the editor until someone publishes again. **Unpublish** takes the page offline and keeps its history.

## Try it locally

After [demo setup](https://github.com/agoodway/blockview/blob/main/vendor/demo/README.md), run these commands from `vendor/demo` for a disposable example. Keep the same database path when restarting the server.

```sh
export BLOCK_VIEW_DEMO_DB="$(mktemp -d)/revisions.sqlite3"
BLOCK_VIEW_SQLITE=1 mix phx.server
```

Open [the editor](http://localhost:4000/persistence?id=notes) and [the reader](http://localhost:4000/published/notes) in separate tabs. Refresh the reader after each step. The demo grants editing and publishing by default. Anyone who can reach the editor can see the draft and its history.

| Action | Lock | Current draft | Reader |
| --- | ---: | --- | --- |
| Open a new page | 0 | None | 404 |
| Write North and wait for **Saved** | 1 | 1 North | 404 |
| Publish version 1 | 2 | 1 North | North |
| Replace North with South and wait for autosave | 3 | 2 South | North |
| Publish version 2 | 4 | 2 South | South |
| Preview version 1, then confirm **Restore version 1** | 5 | 3 North | South |
| Publish version 3 | 6 | 3 North | North |
| Confirm **Unpublish** | 7 | 3 North | 404 |

**Draft only** means the page is offline. **Published** means the saved draft is live. **Unpublished changes** means readers see an older version. Local edits have a separate save status. Correct validation errors and use **Save now** or wait for autosave before publishing, restoring or unpublishing. A stale tab can save a private copy, export its draft or discard local edits and reload.

History shows 20 saves at a time, newest first. Preview leaves the editor open. Undo and Redo affect local edits. Restoring an older snapshot creates a new version even if its content matches today's draft. Restore clears selection and undo history. Publishing and unpublishing preserve both.

## Connect a host

The library's `BlockView.Storage.Lifecycle` works without Ecto. The demo implements the database and authorization boundaries. Start with the [storage guide](storage.md) for the registry, envelope and writer contract.

```elixir
alias BlockView.{Editor, Storage.Session, Storage.Lifecycle}
alias Demo.{Catalog, Persistence}

{:ok, document, head} = Persistence.open_draft(slug)
editor = Editor.new("main", document, Catalog.writing_registry())
session = Session.new(editor, head.revision)
writer = fn document, revision -> Persistence.save(slug, document, revision) end
```

* Forward authorized edits to `Session.handle/3`. Use `Session.save(session, writer)` and `Session.timeout(session, ref, writer)` for manual and timed saves. The default delay is 750 ms. Set `autosave: false` for manual saves. Only a changed valid document creates a snapshot, apart from an explicit first write at lock zero, which may save an empty document.
* Keep the storage head alongside the session. It starts at `%{revision: 0, draft_number: 0, published_number: nil}`. When the writer advances the lock, compute `Lifecycle.next(head, :save)` and check that the new revision equals the writer's result. Reloading just the head could pair your local draft with another writer's lock. Use `Lifecycle.status(head)` for the publication label.
* For publication actions, require a clean, valid, saved session. Match the displayed lock and, for publish, the displayed draft number. Call `Persistence.transition(slug, head, action)` with `:publish`, `:unpublish` or `{:restore, number}`. A successful transition returns `{:ok, document, next_head}`. Update the session lock for pointer changes. For restores, cancel the old timer and build a fresh session with the committed document and lock. Preserve autosave and notification settings and notify once after commit.
* In your transaction, compare the expected lock before treating a save as unchanged. For a lifecycle action compare the complete head. Validate the snapshot against the current registry and verify that a publish target matches the saved draft. Use `Lifecycle.next/2` to compute the change. Atomically update the row under the old lock and append any new snapshot. Roll back both on failure. A repeated publish or unpublish at the current head is a no-op. An old lock is stale even for a retry.

`pages.revision` advances on every committed change. `draft_number` advances only for snapshots. `published_number` selects a snapshot by **both** slug and number. These fields stay out of the document JSON, independent of the document format, host schema version and local editor revision. Store the full envelope with `Storage.dump/3`. Load with `Storage.load/3` so migrations and validation run in memory on every historical read. The 1 MiB JSON interchange limit does not cap database snapshots.

## Access and delivery

Authorize the slug, editing, history, publication and subscriptions on the server. The demo honors the session's `"can_edit"` flag and defaults `"can_publish"` to that value. Restrict these permissions in a real host. Keep draft broadcasts on private topics. Never send draft data to the public client, including via hidden markup or error details.

Use `Demo.Persistence.History.list/2` for metadata and `fetch/2` for one preview. On each public request or reconnect, `published/1` resolves only the selected snapshot. Missing and offline pages return 404. Broken publications and unavailable storage return 503. Recheck the displayed publication before processing visitor responses. An open browser can retain previously delivered content until reload.

## Upgrade and rollback

Stop all writers and back up the SQLite file before upgrading. The demo migrates on startup when `BLOCK_VIEW_SQLITE=1`. Its default path is `vendor/demo/tmp/persistence.sqlite3`. Development accepts an absolute path in `BLOCK_VIEW_DEMO_DB`. ExUnit uses a separate file per VM. Restart every writer on the new code together. An older writer could change the draft without appending a snapshot.

Each legacy row keeps its original document bytes and lock. It gets one initial snapshot numbered 1 at migration time and starts offline. Older edits cannot be reconstructed. Unreadable rows stay intact for repair. **Rolling back removes all snapshots and publication pointers.** Back up first. The latest draft and its lock remain.

## Storage cost

The demo keeps every snapshot. For the three saves above, measure the stored document payload with

```sql
SELECT count(*) AS snapshots, sum(length(CAST(document AS BLOB))) AS bytes
FROM page_revisions WHERE slug = 'notes';
```

The browser example stored 390 bytes (130 bytes per document) across three snapshots. This excludes the current draft in `pages`, metadata, indexes and SQLite overhead. Full copies grow with document size and the number of saves. Measure your workload and plan retention before high-volume use. Preserve snapshots still in use by the draft or publication. A snapshot preserves content only. External assets can change or expire, and current renderers and themes can change how a version looks.

## Verify durability

With Chromium installed for Playwright, run from `vendor/demo`. Each invocation starts and stops its own server. The second invocation checks the restored draft, all three previews and the offline public URL before making any edits.

```sh
(
  set -eu
  scratch=$(mktemp -d)
  trap 'rm -rf "$scratch"' EXIT
  export BLOCK_VIEW_SQLITE=1 BLOCK_VIEW_TEST_PORT=4391
  export BLOCK_VIEW_DEMO_DB="$scratch/revisions.sqlite3"
  export REVISION_RESTART_SLUG="restart-$$"
  mix assets.build
  cd assets
  for phase in seed verify; do
    REVISION_RESTART_PHASE="$phase" npx --no-install playwright test e2e/revisions.spec.js --grep @restart
  done
)
```
