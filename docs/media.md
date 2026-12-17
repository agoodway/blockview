# Media blocks and host uploads

## Add the collection

Merge the optional types into the catalog used for editing, loading and rendering. This leaves the built-ins and their document format unchanged.

```elixir
{:ok, registry} =
  BlockView.builtins()
  |> Map.merge(BlockView.Collections.Media.blocks())
  |> BlockView.Registry.new()
```

The demo reserves `/uploads/files/` for temporary media. Only the upload playground accepts those paths. Use permanent URLs or host-managed asset IDs in saved documents.

Use each module's `defaults/0` for a new block. The standard editor supplies the enclosing form. No hook or upload service is required for URL entry.

| Type | Stored attributes | Authoring |
| --- | --- | --- |
| `audio` | `url`, `title`, `transcript` | Give the player a descriptive title and provide a transcript. |
| `video` | Audio fields plus `captions` | Use a direct media source and an English WebVTT URL. For an absolute caption URL the player requests anonymous CORS, so configure both servers accordingly. |
| `gallery` | `items`, a list of up to 12 maps with `url` and `alt` | Fill the last row to add another. Clear both fields to remove a row. Describe each meaningful image and leave decorative alt text empty. |
| `file` | `url`, `label` | Name the document and format. For cross-origin downloads the destination should send an attachment disposition. |

All fields except the gallery list are UTF-8 strings. Empty sources render placeholders. The collection accepts HTTPS with an ASCII hostname, no credentials and a valid port, or a root-relative path such as `/media/clip.mp4`. Each local segment starts with a letter, digit, underscore or hyphen and may also contain dots after the first character. Local queries, fragments, escapes, traversal and protocol-relative URLs are rejected. The browser contacts the destination directly. Apply your own origin policy and CSP where necessary. The library does no fetching, transcoding or storage.

## Host-managed files

In the SQLite demo, open `/persistence?id=notes` and start editing. Choose **Add → Upload media**, drop one file on a block or paste a file into the editor. A drop on an image replaces it. Paste inserts after the active block. Use **Add photo** for a gallery. **Media library** searches files for this document, including earlier uploads. A successful change is one undo step. Removing the block or undoing it keeps the bytes for history.

### Configure a LiveView

Register `blockViewHooks(Sortable)` as in the [setup guide](../README.md) and import `block_view/priv/static/media_picker.css` with the editor styles. Build the configuration from authorized socket assigns. Renew the generation when replacing the draft, including on import, restore or reload.

```elixir
context = %{actor: current_user, document_id: page.id, editor_id: editor.id, generation: make_ref()}
media = BlockView.Media.new(MyApp.Media, context)
ids = BlockView.Media.Source.references(editor.document) |> Enum.map(&elem(&1, 0))
assign(socket, media: media, media_urls: MyApp.Media.resolve(ids, context))
```

```heex
<BlockView.editor editor={@editor} media={@media} media_urls={@media_urls} />
<BlockView.render
  id="public"
  document={@published}
  registry={@registry}
  media_urls={@public_urls}
/>
```

`BlockView.Writing.editor` takes the same two props. Omitting `media` leaves URL editing available. The picker mounts only in edit mode, outside block forms. Headless editors and readers omit it. Hiding the toolbar with `show_toolbar={false}` keeps configured image controls and file paste/drop. A custom Add button inside the editor can set `type="button" data-bv-media-action="insert_after"` and `data-block-id` to an anchor. Omit the anchor outside a row to append at the root.

### Implement the adapter

Declare `@behaviour BlockView.Media`. [Demo.Media.Durable](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo/media/durable.ex) is a working example. The library requires neither Ecto nor a particular storage provider.

| Callback | Contract |
| --- | --- |
| `options(context)` | Return LiveView upload options such as `[accept: ~w(.png .jpg), max_file_size: 5_242_880]`. The component handles one file, progress and automatic consumption. |
| `authorize(context, action, id_or_nil)` | Return `:ok` or `{:error, reason}` for `:upload`, `:list`, `:attach` or `:read`. Enforce actual read access in resolution and delivery too. |
| `upload(file, context)` | Verify and store the file, then return `{:ok, %{kind: :image, source: {:asset, "a_1"}}}` or `{:error, reason}`. Kinds are `:image`, `:audio`, `:video` and `:file`. A permanent public URL can use `{:url, "https://cdn.example.org/photo.png"}` instead. |
| `resolve(ids, context)` | Return an authorized map such as `%{"a_1" => "/images/a_1"}`. Use HTTPS or safe root-relative paths. Omit unavailable IDs to render placeholders. |
| Optional `list(query, cursor, context)` | Return `{:ok, items, next_cursor_or_nil}` or `{:error, reason}`. Start with a nil cursor. Each item is an ID-backed asset with a `:label` and optional `:thumbnail_url`. Omit the callback or deny listing to hide the library. An author with list and attach access can reuse files even if upload access is denied. |

The file map carries `:path`, `:name`, `:mime`, `:size` and `:request_id`. Read the path during the callback. Treat name, size and MIME as untrusted. Use the request ID within the document scope to make storage idempotent. Supported errors are `:invalid`, `:too_large`, `:forbidden`, `:unavailable`, `:stale` and `:busy`. Retry starts a new request.

### Apply a result

Handle the server message in the parent LiveView. See [PersistenceLive](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/live/persistence_live.ex) for the full implementation.

1. Match `{:block_view_media, editor_id, generation, request_id, target, asset}` against the current editor and generation. Accept each request once. Recheck edit permission, asset ownership, kind and attachment permission. Keep the context and captured target on the server.
2. Call `BlockView.Media.Target.commands(target, editor, generation, asset)` on the latest editor. On `{:ok, commands}`, use `BlockView.Storage.Session.transact(draft, commands)` to apply the change and schedule autosave. Without storage, use `BlockView.Editor.transact(editor, commands)` and check the returned editor’s errors. Keep the previous draft on failure.
3. Refresh the URL map when references or permissions change. Acknowledge with `send_update(BlockView.Media.Picker, id: "bv-media-" <> editor_id, result: {request_id, outcome})` where outcome is `:ok` or `{:error, reason}`. The component ignores obsolete acknowledgements.

Validate references on every other entry path too. Pass a document validator returning `:ok` or `{:error, reason}` to `Session.handle/4` and `Session.import_json/4`. Recheck before writing, copying and publishing. Structural validation alone cannot establish who owns an ID.

### Retention and delivery

An ID-backed block or gallery item stores `"url" => "", "asset_id" => "a_1"` alongside its metadata. IDs contain 1–128 ASCII letters, digits, underscores or hyphens. An explicit URL change can send `%{"asset_id" => nil, "url" => url}` to remove the ID. A URL-only document needs no new fields. Never save delivery URLs, credentials, transfer handles or bytes in JSON. Resolve historical, draft and published documents separately. Refresh expiring links before expiry or omit them until access is restored.

The demo stores immutable files up to 5 MiB each in SQLite. Author URLs are bound to a demo session. Public requests check the current published snapshot each time, so replacing an image in a draft cannot expose it. Unpublishing revokes public links. **Save my copy** grants the copy access to referenced files. A failed attachment can leave a private upload in the library. Keep files while any draft, snapshot or copy needs them.

Production hosts need their own authentication, quotas, file inspection, retention policy and delivery controls. The demo assumes local author access and uses limited file signature checks. It does not transcode media, clean up orphaned files or support direct multipart transfers. A permanent public URL remains public independently of publication state.

## Try the temporary Phoenix example

Run the demo from `vendor/demo` with `npm ci --prefix assets`, `mix setup` and `mix phx.server`. Open [the upload page](http://localhost:4000/uploads). Choose one file and select **Upload and insert**. Try the small fixtures in `vendor/demo/test/fixtures/media`. Check the gallery option to start a gallery or append to the selected top-level gallery. Switch to **View** to check the output. **Reset and remove files** revokes this draft's links.

The page accepts up to 5 MiB per file. PNG and JPEG create image blocks, WAV creates audio, MP4 creates video and PDF creates a download. The demo checks actual size, declared size, extension, MIME and file signatures. Its limited checks include a 40 megapixel PNG limit, a leading WAV format chunk and common MP4 brands. These checks can reject valid variants and do not guarantee integrity, safety or codec support.

## Integrate the host example

1. Keep `Demo.Media.Store` supervised before `DemoWeb.Endpoint`. Keep the browser route `live "/uploads", UploadsLive` and the separate `get "/uploads/files/:token", UploadController, :show` outside the HTML-only pipeline. The route and supervisor entries are included in the demo.
2. Use `DemoWeb.UploadsLive.new_editor/0` as the catalog example. Only the upload page overrides `"image"` with `DemoWeb.Blocks.UploadImage` to accept opaque local references. For permanent HTTPS image URLs the built-in image works directly. Keep temporary references out of saved documents.
3. Authorize the LiveView before enabling uploads and again before dispatching events. This local demo defaults to write access and honors the host session's `"can_edit" => false`. Use `allow_upload/3` with `Demo.Media.options/0`, mount the separate upload form, and consume only completed entries. LiveView manages temporary files and cancellation.
4. Call `Demo.Media.insert/4` inside the consumption callback. It validates the file, stages insertion and attributes together with `Editor.transact/2`, then stores the bytes. Assign the returned editor only on success. Failures leave the current document unchanged. Undo removes a new upload in one step. Redo reuses the same stored object.
5. Replace `Demo.Media.Store` and the serving policy for durable use. The demo keeps up to 128 objects and 64 MiB total in one node's memory. Anyone with a random 128-bit link can fetch its bytes. The controller sets the MIME, disables sniffing and caching, supports single start-based byte ranges and forces PDF attachments. Client filenames never determine paths or headers.

Removing a block leaves its bytes available for duplicates and undo. Reset or LiveView process exit releases all objects owned by that view. Reload, disconnect and server restart can lose the entire draft. For persistent documents, use authenticated access or expiring links, quotas, content inspection and a cleanup policy covering abandoned uploads, saved revisions and shared references.

## Verify

The test flag enables a two-editor fixture route at compile time. Use it only for local testing. From the repository root, with dependencies installed, run

```sh
export BLOCK_VIEW_TEST_PORT=4208 ERL_FLAGS='+S 4:4'
export BLOCK_VIEW_MEDIA_TEST=1 BLOCK_VIEW_SQLITE=1
export BLOCK_VIEW_DEMO_DB="$(mktemp -d)/media.sqlite3"
mix test test/block_view/media_*test.exs test/block_view/collections/media_test.exs
node --test test/js/media_picker.test.mjs
(cd vendor/demo && mix test && mix assets.build)
(cd vendor/demo/assets && npx --no-install playwright test media_input media_library durable_media uploads)
```

## Open Margin image editing

Register `blockViewHooks()` from `priv/static/block_view.mjs` and import `priv/static/open_media.css` for the [Open Margin](open-margin.md) image controls. The width handles use the existing small, medium and large values (50%, 75% and 100%). Use the arrow keys or the width selector to resize without dragging. The URL dialog waits for the browser to load the replacement before submitting it. Keep server-side validation in place.

The demo host also accepts its own bundled photo through `DemoWeb.Blocks.JournalImage`. The standard package validates HTTPS sources. The local upload example at `/uploads` supports replacement of a selected image while retaining its caption, alternative text and undo history.
