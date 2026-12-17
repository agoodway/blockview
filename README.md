# BlockView

[![CI](https://github.com/agoodway/blockview/actions/workflows/ci.yml/badge.svg)](https://github.com/agoodway/blockview/actions/workflows/ci.yml)
[![Hex.pm](https://img.shields.io/hexpm/v/block_view.svg)](https://hex.pm/packages/block_view)
[![Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/block_view)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

BlockView is an Elixir library for building a block editor inside an existing Phoenix LiveView. Authors can edit, insert, duplicate, move and delete blocks. Applications provide the available components, decide who can edit and store the resulting document.

Includes text, heading, image and divider blocks. The [demo](https://github.com/agoodway/blockview/tree/main/vendor/demo) adds a callout without modifying the package. Flat documents keep the v1 envelope. Optional layouts add nested slots in v2. The host registry resolves type names to trusted components.

## Try the demo

Use Elixir 1.20 on OTP 28, Node.js and npm. No database is needed.

```sh
cd vendor/demo
npm ci --prefix assets
mix setup
mix phx.server
```

Open [Journal](http://localhost:4000/journal) to try the Open Margin editor. Click the title to edit it, select text to format it or use a block’s grip for actions. The toolbar includes undo, redo, search and a theme switcher. Open the document menu to start a new draft or preview different screen widths. The demo autosaves to a unique URL in server memory.

In [the document editor](http://localhost:4000/editor), choose **Start writing** to focus a new paragraph or **Add block** to open the picker. Open the block grip for **Settings** or drag it to move a block. **View** exits editing mode. **Save** writes to the demo server's memory. Reloading a saved document keeps your work until the server stops. Use the demo locally with non-sensitive data.

## Explore the editor

Open the [playground](http://localhost:4000/playground) for the live JSON inspector, gallery, custom block source, theme switcher and performance lab. Its navigation links to the other demos. Try [two independent editors](http://localhost:4000/two-editors) side by side. Both support slash commands, inline formatting and their own undo history.

| Capability | Guide | Demo |
| --- | --- | --- |
| Open Margin and responsive preview | [Open Margin](docs/open-margin.md) | `/journal`, `/layouts/landing` |
| Transactions, undo, selection and clipboard | [Engine](docs/engine.md) | `/editor`, `/two-editors` |
| Rich text and Markdown shortcuts | [Writing](docs/writing.md) | `/writing` |
| Editor themes, slots and headless UI | [Appearance](docs/appearance.md) | `/appearance` |
| Reader styles and custom published HTML | [Publishing themes](docs/publishing-themes.md) | `/playground/themes` |
| Generated forms and custom blocks | [Authoring](docs/authoring.md) | `/playground/examples?type=testimonial` |
| Responsive layouts and nested editing | [Layouts](docs/layouts.md) | `/layouts` |
| Autosave, import, migrations and conflicts | [Storage](docs/storage.md) | `/persistence` |
| Restore a draft or publish a saved version | [Revision history and publishing](docs/revision-history.md) | `/persistence?id=notes` and `/published/notes` |
| Writing and marketing collections | [Collections](docs/writing-blocks.md) | `/writing-blocks` |
| Host uploads and media library | [Media](docs/media.md) | `/persistence?id=notes`, `/uploads` |
| Forms, tabs, accordions and LiveComponents | [Interactions](docs/interactive.md) | `/interactive` |
| Gallery and profiling | [Playground](docs/playground.md) | `/playground/performance` |

For a persistent draft, start the demo with `BLOCK_VIEW_SQLITE=1 mix phx.server` and open `/persistence?id=notes`. Wait for **Saved**, then publish the version to make it visible at `/published/notes`. Later saves and restores leave that publication unchanged. SQLite is optional. Choose **Add → Upload media** while editing to persist files or reuse an item from this document’s library. Only the separate `/uploads` playground expires files on reset or disconnect.

## Embed in a LiveView

BlockView requires Elixir 1.19.4 or later in the 1.x series, Phoenix 1.8 and LiveView 1.2. CI tests the library on Elixir 1.19.4 with OTP 27.3.4 and Elixir 1.20 with OTP 28.

Add `block_view` to your list of dependencies in `mix.exs`, then run `mix deps.get`.

```elixir
def deps do
  [
    {:block_view, "~> 0.1.1"}
  ]
end
```

Open Margin is the default editor and reader. [Register the hooks and styles](#editor-assets) before using the editor. To keep the classic interface, pass `margin={false}` to both `BlockView.editor` and `BlockView.render`.

The parent LiveView owns the state. Here is a minimal example for a page where the visitor may edit a private, unsaved draft.

```elixir
defmodule MyAppWeb.DraftLive do
  use MyAppWeb, :live_view
  alias BlockView.{Document, Editor, Registry}

  def mount(_params, _session, socket) do
    {:ok, registry} = Registry.new(BlockView.builtins())
    editor = Editor.new("draft", Document.empty(), registry)
    {:ok, assign(socket, :editor, editor)}
  end

  def render(assigns) do
    ~H"""
    <BlockView.editor editor={@editor} />
    """
  end

  def handle_event("block_view:" <> _ = event, params, socket) do
    {:noreply, update(socket, :editor, &Editor.handle(&1, event, params))}
  end
end
```

Use a unique editor ID on each page. For multiple editors, dispatch using the submitted `editor_id` against a fixed set of allowed IDs. Authorize edits and saves in the host. A mode toggle is only a UI control. Use your Phoenix JSON encoder (Jason by default).

## Store and display content

Save `editor.document` when `editor.errors == %{}`. The host chooses storage and JSON encoding. Keep the full envelope, including its version. Call `BlockView.Editor.mark_saved/1` after a successful write of the current draft.

```json
{"version":1,"blocks":[{"id":"a","type":"text","attrs":{"content":"Hello"}}]}
```

Decode stored JSON using string keys. Call `BlockView.Codec.load(decoded, registry)` before passing the result to `Editor.new/3` or displaying it. On `{:error, reason}`, preserve the original data and report the error. This protects documents when a block has been removed from the host's registry. Never replace a failed load with an empty document and save over it.

For a display-only page, assign the validated document and registry, then render this component without wiring editor events.

```heex
<BlockView.render id="article" document={@document} registry={@registry} />
```

Give each reader a unique ID. Use `classes`, a named `theme`, `renderers` or `headless` to [customize the published output](docs/publishing-themes.md) independently of the editor. Compare [seven live previews](http://localhost:4000/playground/themes) of one draft.

Interactive blocks can still handle visitor actions on a display-only page. See the [response contract](docs/interactive.md).

## Add a custom block

Run `mix block_view.gen.block PricingCard` in your Phoenix app to [generate a block and test](docs/generator.md).
Register the generated module in your catalog. The demo already includes a [pricing card](http://localhost:4000/playground/gallery?type=pricing_card) from a separate [collection](docs/collections.md).
See [authoring](docs/authoring.md) for controls, [metadata](docs/block-metadata.md) for discovery, [custom fields](docs/custom-fields.md) for reusable inputs and [migrations](docs/block-migrations.md) for older documents.

Implement `BlockView.Block` in a Phoenix function component. Define allowed attributes in `defaults/0`, describe the menu label in `metadata/0`, and validate complete attribute maps in `validate/1`. The editor supplies the form. Use fields named `attrs[content]` and escape user content with normal HEEx interpolation. Optional `settings/0` entries generate select controls.

See the [demo callout](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/blocks/callout.ex) for a complete example. Extend the catalog in the application.

```elixir
types = Map.put(BlockView.builtins(), "callout", DemoWeb.Blocks.Callout)
{:ok, registry} = BlockView.Registry.new(types)
```

Choose stable type names. The same registry must be available when loading and displaying saved documents.

## Editor assets

Point your bundler's `block_view` alias at the installed package directory, link the generated stylesheet in your layout and merge the hooks into your LiveSocket options.

```js
import "block_view/priv/static/block_view.css"
import "block_view/priv/static/open_margin.css"
import "block_view/priv/static/margin_controls.css"
import "block_view/priv/static/open_media.css"
import "block_view/priv/static/media_picker.css"
import {blockViewHooks} from "block_view/priv/static/block_view.mjs"

const hooks = {...existingHooks, ...blockViewHooks()}
```

For dragging, install `sortablejs`, import `Sortable`, register `blockViewHooks(Sortable)` and pass `sortable={true}` to `<BlockView.editor>`. Classic controls work with only `block_view.css` and LiveView. The [writing layer](docs/writing.md) adds inline formatting to native text and heading blocks. See the [demo client](https://github.com/agoodway/blockview/blob/main/vendor/demo/assets/js/app.js).

## Verify

From the repository root, with the demo dependencies installed as above, run the following checks.

```sh
mix deps.get
mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
mix test
node --test test/js/*.test.mjs
MIX_ENV=test mix run --no-start scripts/measure.exs
(cd vendor/demo && mix test)
(cd vendor/demo/assets && npx playwright install chromium && BLOCK_VIEW_SQLITE=1 npx playwright test)
scripts/check-package
```

The final check builds a local Hex archive, extracts it outside the repository, compares all tracked library and static files, then exercises a minimal consumer without Ecto and an isolated copy of the demo against those files. It publishes nothing.

## License

BlockView is released under the [MIT License](LICENSE).

[Design](docs/design.md)
