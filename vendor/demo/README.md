# BlockView demo

From `vendor/demo`, run `npm ci --prefix assets`, `mix setup` and `mix phx.server`.
Open [Journal](http://localhost:4000/journal) to try [Open Margin](../../docs/open-margin.md). Click a paragraph, type `/` for blocks or use the grip to open actions. Your draft autosaves at its unique URL until the server stops. Choose **New document** from the document menu to start from scratch.

Open [the document editor](http://localhost:4000/editor) and choose **Start writing** or **Add block**. While editing, choose **Add → Upload media** to upload a PNG, JPEG, WAV, MP4 or PDF up to 5 MiB. In an empty image block, click anywhere in the dashed area to choose an image, drop one onto it, or use **From URL**. The editor writes files to `tmp/editor-uploads/` under the demo directory. Set `BLOCK_VIEW_UPLOAD_DIR` to override that path. File links are public to anyone who has them. Files survive undo, block removal and restarts until you remove them manually. The editor documents themselves live in memory. Use the SQLite example below for persistent documents.

Use the grip or **More actions** to open block settings. Save before opening **Preview**, which displays the last saved version.

- `/editor` edits the document named `main`. Use `/editor/:id` for another document.
- `/preview/:id` renders a saved document without editing controls.
- `/two-editors` opens two editable field notes with matching block IDs and independent histories.
- `/playground` links to the editable gallery, host examples, inspector and performance lab.
- `/writing`, `/writing-blocks` and `/appearance` use disposable examples. Choose **Classic** in Appearance to try the original controls.
- `/layouts/landing` opens the Northbound landing page with resizable columns and device previews.
- `/layouts/:id` edits a nested page with a live preview and in-memory saves.
- `/interactive` demonstrates visitor forms, tabs and trusted LiveComponents.
- `/uploads` uses temporary, session-owned files. Anyone with the link can read them until reset or disconnect.
- `/persistence?id=notes` enables rich writing, nested editing, autosave and [revision history](../../docs/revision-history.md) when started with `BLOCK_VIEW_SQLITE=1 mix phx.server`. The database in `tmp/persistence.sqlite3` survives server restarts. Set `BLOCK_VIEW_DEMO_DB` to an absolute path to use a separate development database.
  While editing, choose **Add → Upload media**, paste an image or drop a file. Open **Media library** to reuse a file in the same document. The [host adapter](../../docs/media.md) stores files in SQLite, including those referenced by older versions. Only the current publication serves public files. The demo assumes local author access and should stay on a trusted machine.
- `/published/notes` shows the last explicitly published version. Draft saves and restores leave it unchanged. Before first publication and after unpublishing it returns 404.
- `/smoke` checks the library version and LiveView connection.

This is a local demo with no login. Anyone with access can change documents.
The in-memory store is cleared on server restart.

Run `mix test` for the host suite. From `assets`, run `npx playwright install chromium`
once and `BLOCK_VIEW_DEMO_DB="$(mktemp -d)/browser.sqlite3" BLOCK_VIEW_SQLITE=1 BLOCK_VIEW_MEDIA_TEST=1 npx playwright test` to test a fresh database on port 4101.
