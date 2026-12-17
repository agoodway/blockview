# Publishing themes

Use `BlockView.render/1` to show the same document with a different design. Open [Publishing themes](http://localhost:4000/playground/themes) in the running demo. Edit the title or a nested paragraph, then undo. All seven previews follow the same draft.

## Start with a scoped stylesheet

Give every reader and editor on the page a unique, stable ID. In a LiveView with an existing `@editor`, put a reader beside the editor or show it conditionally for a publication preview.

```heex
<BlockView.editor editor={@editor} />
<BlockView.render
  id="article"
  document={@editor.document}
  registry={@editor.registry}
  classes={%{root: "field-notes", heading: "chapter"}}
/>
```

Import your styles after the [Open Margin assets](open-margin.md#integration). Keep selectors scoped to the reader so other previews and the editor keep their typography.

```css
.field-notes[data-bv] { --bv-prose: Georgia, serif; }
.field-notes[data-bv] .bv-list .chapter .bv-heading { letter-spacing: -.03em; }
```

**View** in the editor hides controls and keeps the authoring design. Standalone readers accept publication options independently. On a public page, pass the document validated by `BlockView.Codec.load/2` and the registry used to load it. Save only the versioned document. No additional publication step, database or JavaScript is required for static content.

## Reuse a named theme

Define a module in your app. BlockView calls `theme/0` once per reader render. Each key is optional. The base defaults to `"light"`, and the class and renderer maps default to empty.

```elixir
defmodule MyApp.Publication do
  @behaviour BlockView.PublicationTheme

  @impl true
  def theme do
    %{base: "dark", classes: %{root: "field-notes", heading: "chapter"}}
  end
end
```

```heex
<BlockView.render
  id="night-edition"
  document={@document}
  registry={@registry}
  theme={MyApp.Publication}
  classes={%{"heading" => "lead-title"}}
/>
```

This reader keeps the dark base and `field-notes` root. The heading class becomes `lead-title`. An explicit entry replaces the entire value for that key, including all utility tokens in a class string. The same rule applies to `renderers`. For just the built-in color scheme, use `theme="dark"` or the default `theme="light"`.

- The atom `:root` selects the reader. The string `"root"` refers to a registered block type named root.
- Use atoms or strings for block classes. Within one map, choose one spelling per type. Open Margin adds top-level classes to `.bv-block`. Nested blocks, classic readers and headless readers get a plain wrapping `div` only for a nonblank class.
- Keep module choices in trusted app code. Never construct modules or atoms from documents, URL parameters or events. Unknown types in options, duplicate normalized class keys and invalid callbacks raise `ArgumentError` before rendering content. Unavailable content stays inert.

## Supply all styling

Classic markup (`margin={false}`) retains the package root attributes and renders blocks directly. Headless takes precedence over either margin setting. Its root is a `div` with the supplied ID, `data-bv-reader="headless"` and any host class. Semantic elements, authored marks, stable IDs and visitor behavior remain. The app controls spacing, responsive media and layout. Host and third-party components can still supply their own styles.

For example, in an app using Tailwind, keep complete class names in a host file scanned by Tailwind. These utilities work with the built-in registry. The descendant selector targets the heading inside its wrapper.

```heex
<BlockView.render
  id="plain"
  document={@document}
  registry={@registry}
  headless
  classes={%{
    root: "mx-auto max-w-3xl px-4 [&_img]:max-w-full",
    heading: "mt-8 [&_h1]:text-4xl",
    text: "my-4 leading-relaxed"
  }}
/>
```

## Replace the published HTML

Use a renderer to change the semantic element or put a class directly on it. The registry still validates attributes. The replacement receives `@block`, `@registry`, `@editing` set to false, `@editor_id` (the reader ID), `@publication` and `@id` (the reader-scoped content ID). Keep `@id` on the element and use normal HEEx interpolation to escape text.

```elixir
defmodule MyAppWeb.Figure do
  use Phoenix.Component

  def render(assigns) do
    assigns = assign(assigns, :attrs, assigns.block["attrs"])

    ~H"""
    <figure id={@id} class="plate">
      <img :if={@attrs["url"] != ""} src={@attrs["url"]} alt={@attrs["alt"]} />
      <figcaption :if={@attrs["caption"] != ""}>{@attrs["caption"]}</figcaption>
    </figure>
    """
  end
end
```

```heex
<BlockView.render
  id="illustrated"
  document={@document}
  registry={@registry}
  renderers={%{"image" => MyAppWeb.Figure}}
/>
```

The replacement applies to every image, including images inside [layouts](layouts.md). Renderer keys must be registered type strings. To make this the default for a named theme, include the same `:renderers` map in its `theme/0` result.

For a registry with the built-in section layout, add `"section" => MyAppWeb.Section` to that map. Use `BlockView.Publication.children/1` once for each slot you want to display. It preserves child order and passes the same reader options to descendants. Missing declared slots render nothing. Undeclared names raise an error.

```elixir
defmodule MyAppWeb.Section do
  use Phoenix.Component

  def render(assigns) do
    ~H"""
    <section id={@id}>
      <BlockView.Publication.children publication={@publication} block={@block} name="content" />
      <BlockView.Publication.children publication={@publication} block={@block} name="footer" />
    </section>
    """
  end
end
```

## Keep visitor events local

Register `interactiveHooks()` on every LiveSocket showing tabs, including headless readers. Forms send `block_view_response` to the host LiveView. Match the scope to an authorized document, resolve the block there, validate the response and display the receipt only in that pane. Keep LiveComponent IDs scoped to the reader. See [interactive blocks](interactive.md) for the hook and response handler and [ThemesLive](https://github.com/agoodway/blockview/blob/main/vendor/demo/lib/demo_web/live/themes_live.ex) for a multi-reader example.
