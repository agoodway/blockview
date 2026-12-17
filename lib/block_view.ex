defmodule BlockView do
  @moduledoc """
  Compose and edit structured documents with Phoenix LiveView.
  The host owns the editor state and storage. Only pass documents validated
  with `BlockView.Codec.load/2` or created by the editor to these components.
  """
  use Phoenix.Component
  alias BlockView.Blocks

  @doc "The standard catalog. Extend this map before calling BlockView.Registry.new/1."
  def builtins do
    %{
      "text" => Blocks.Text,
      "heading" => Blocks.Heading,
      "image" => Blocks.Image,
      "divider" => Blocks.Divider
    }
  end

  @doc """
  Publish a validated document under a unique reader ID.

  Defaults to light Open Margin. Set `theme` to `"dark"` or a trusted
  `BlockView.PublicationTheme` module. Set `margin={false}` for classic markup
  or `headless` to omit package presentation in either mode.

  `classes` maps `:root` and block types to CSS classes. `renderers` maps registered
  type strings to trusted modules exporting `render/1`. Both override matching
  theme entries for this reader only, including nested blocks.
  """
  attr :id, :string, required: true
  attr :media_urls, :map, default: %{}
  attr :document, :map, required: true
  attr :registry, :map, required: true
  attr :margin, :boolean, default: true
  attr :theme, :any, default: "light"
  attr :headless, :boolean, default: false
  attr :classes, :map, default: %{}
  attr :renderers, :map, default: %{}
  def render(assigns), do: BlockView.Renderer.render(assigns)

  @doc """
  Render a controlled editor. Dispatch block_view events to BlockView.Editor.handle/3.
  Set sortable only when the host registers the BlockViewSortable list hook.
  Open Margin is the default. Register blockViewHooks() with LiveSocket and
  import open_margin.css, margin_controls.css and open_media.css after block_view.css.
  Set margin to false for classic controls.
  To enable uploads in either layout, pass a server-built BlockView.Media config
  as media, register blockViewHooks() and import media_picker.css. The host
  handles picker completion and supplies authorized display URLs via media_urls.
  The built-in toolbar appears only in edit mode by default. View mode offers
  a standalone Edit button or blank document actions. Set show_toolbar={true}
  to keep the toolbar in both modes. Custom slots control their own visibility.
  Set show_toolbar={false} to omit the document toolbar, including any toolbar
  slot. Supply your own mode toggle and insertion button for blank documents.
  The default toolbar adapts to the registry. Its theme switch updates this
  editor locally. Pass on_toggle_theme with an event or JS command to control
  the theme from the host instead. The optional root_hook names a separate LiveSocket hook on the editor section.
  Headless removes default controls, empty hints and package styling. Content
  forms, validation alerts, supplied slots and event handling remain available.

  Each slot replaces its default and receives a map through `:let` with `editor`.
  Toolbar also receives `editing`. Row actions receive `block`, `label`, `selected`,
  `first`, `last`, `sortable` and `settings`. Menu receives `entries`, filtered
  `matches`, `query`, `after_id` and `close`. Settings receives `block`, `settings`
  and `close` inside the update form. Both panels supply a LiveView JS close command.
  """
  attr :media, :map, default: nil
  attr :media_urls, :map, default: %{}
  attr :editor, :map, required: true
  attr :sortable, :boolean, default: false
  attr :margin, :boolean, default: true
  attr :theme, :string, values: ~w(light dark), default: "light"
  attr :headless, :boolean, default: false
  attr :show_toolbar, :boolean, default: nil
  attr :on_toggle_theme, :any, default: nil
  attr :root_hook, :string, default: nil
  attr :label, :string, default: "Block editor"
  slot :toolbar
  slot :row_actions
  slot :menu
  slot :settings
  def editor(assigns), do: BlockView.EditorView.render(assigns)
end
