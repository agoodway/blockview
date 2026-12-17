# Interactive blocks

Open `/interactive` in the running demo. Try the Sunday tab, expand the fee question, send a drawing suggestion and click Cheer. Edit the draft or duplicate the counter. The visitor copy renders the same document through `BlockView.render/1` and keeps its own controls and component state. The demo holds the latest receipt per pane in socket assigns. Reloading resets everything.

## Install in a host

Keep the default catalog unchanged. Merge only the types you want into the registry used for loading, editing and rendering. A host module supplies the trusted component choices.

```elixir
defmodule MyWeb.Widgets do
  use BlockView.Collections.Interactive.Embed,
    components: %{"poll" => MyWeb.PollComponent}
end

alias BlockView.Collections.Interactive

blocks = Interactive.blocks() |> Map.put("live_component", MyWeb.Widgets)
{:ok, registry} = BlockView.Registry.new(Map.merge(BlockView.builtins(), blocks))
```

Import the styles after the base stylesheet and register the tabs hook on **every LiveSocket that renders tabs**, including read-only pages. Preserve existing hooks.

```js
import { interactiveHooks } from "block_view/priv/static/interactive.mjs"
import "block_view/priv/static/interactive.css"

const hooks = { ...blockViewHooks(Sortable), ...interactiveHooks() }
```

Use a distinct DOM-safe scope for each editor or render on a page. Pass a document loaded through `BlockView.Codec.load/2`. Each block uses the standard string-keyed attributes and works in flat v1 documents.

| Type | Attributes | Visitor behavior |
| --- | --- | --- |
| `accordion` | `label` and 1–12 `items` | Native details and summary elements open independently, even without JavaScript. |
| `tabs` | `label` and 2–12 `items` | The hook switches panels on click, Left/Right, Home or End. Tab moves from the active tab to its panel. Without the hook only the first panel is visible. |
| `form` | `prompt`, `submit` and `kind` (`text`, `email` or `textarea`) | A required answer goes to the parent LiveView. |
| `live_component` | `component` (allowlisted key or empty string) | A connected LiveComponent handles its own targeted events. |

Items are an ordered list of maps such as `%{"title" => "Sunday", "body" => "Sketch walk"}`. Group labels, titles, prompts and button labels require nonblank text up to 256 bytes. Bodies allow 16,000 bytes of escaped text. The section count control appends defaults or drops trailing sections. Selection and disclosure state stay in the browser.

## Handle responses in the parent LiveView

For a single `<BlockView.render id="reader" ... />` backed by an authorized flat document, a minimal handler is

```elixir
def handle_event("block_view_response", %{"block_id" => id} = params, socket) do
  block = Enum.find(socket.assigns.document["blocks"], &(&1["id"] == id))

  case BlockView.Collections.Interactive.Form.response("reader", block, params) do
    {:ok, answer} -> {:noreply, assign(socket, receipt: {id, answer})}
    {:error, _} -> {:noreply, assign(socket, receipt: :invalid)}
  end
end

def handle_event("block_view_response", _, socket), do: {:noreply, socket}
```

Treat `scope`, `block_id` and `answer` as untrusted. Authorize the visitor, choose the current document for an allowed scope and resolve the block server-side. For layouts, search the authorized tree by ID. The helper checks scope, form type, ID and answer using that block's format. It returns a trimmed answer up to 254 characters for short text or email and 2,000 for long text, with an 8,000-byte input cap. Email receives a basic address shape check. The host controls further validation, abuse protection, acknowledgement and storage. Never merge responses into document attributes.

Only dispatch authorized `"block_view:" <> _` events to the editor. A selected form block shows author fields inside the editor's existing form. Unselected forms can still submit while another block is edited. Pages that include forms need the response handler even if they have no editor.

## Embed ownership

The default embed catalog has no choices. The empty key is an inert insertion default. Unknown keys fail validation and display an unavailable message if an allowlist changes after loading. Only trusted map values that identify LiveComponents can mount. The block supplies a stable `@id` derived from scope and block ID, with no arbitrary assigns. Use it on the component root, derive child IDs from it and set `phx-target={@myself}` on event controls. Authorize component actions inside the host. Removing a component, including switching it to its editing fields, can reset its local state.

See [InteractiveLive](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/live/interactive_live.ex) for the complete counter and response handlers. The shared demo catalog uses `DemoWeb.InteractiveLive.Widgets` for the `live_component` entry. [Responses](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/responses.ex) checks the render scope and finds the submitted form in the current document, including nested slots. The shared demo pages acknowledge valid answers without saving them.
