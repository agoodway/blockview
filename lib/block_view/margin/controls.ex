defmodule BlockView.Margin.Controls do
  @moduledoc false
  use Phoenix.Component
  alias Phoenix.LiveView.JS

  defdelegate description(type), to: BlockView.Metadata

  @icons %{
    "plus" => "M12 5v14M5 12h14",
    "close" => "M6 6l12 12M6 18 18 6",
    "grip" => "M9 5h.1M15 5h.1M9 12h.1M15 12h.1M9 19h.1M15 19h.1",
    "search" => "M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0ZM15 15l6 6",
    "select" => "M4 16 17 3l4 4L8 20l-5 1ZM14 6l4 4",
    "settings" => "M4 7h6m4 0h6M4 17h11m4 0h1M10 4v6h4V4ZM15 14v6h4v-6Z",
    "turn" => "M4 7h16l-4-4M20 17H4l4 4",
    "copy" => "M8 8h12v12H8zM4 16V4h12",
    "cut" =>
      "M8 7a3 3 0 1 1-6 0 3 3 0 1 1 6 0M8 17a3 3 0 1 1-6 0 3 3 0 1 1 6 0M7 9l13 10M7 15 20 5",
    "paste" => "M8 5H4v16h16V5h-4M8 3h8v5H8z",
    "before" => "M4 16h16M12 3v9M8 8l4-5 4 5",
    "duplicate" => "M8 8h12v12H8zM4 16V4h12",
    "up" => "M12 20V4m-7 7 7-7 7 7",
    "down" => "M12 4v16m-7-7 7 7 7-7",
    "move_to" => "M4 12h16m-7-7 7 7-7 7",
    "delete" => "M3 6h18M9 6V3h6v3M6 6l1 15h10l1-15M10 10v7m4-7v7",
    "layers" => "M3 8l9-5 9 5-9 5ZM3 12l9 5 9-5M3 16l9 5 9-5",
    "text" => "M4 5h16M4 10h12M4 15h16M4 20h9",
    "heading" => "M5 4v16M19 4v16M5 12h14",
    "byline" =>
      "M11 8a3.5 3.5 0 1 1-7 0 3.5 3.5 0 0 1 7 0ZM2 19a5.5 5.5 0 0 1 11 0M15 8h7m-7 5h5",
    "image" => "M3 4h18v16H3zM3 16l6-6 6 6 3-3 3 3M16 8h.1",
    "divider" => "M3 12h18",
    "quote" => "M4 7h6v7l-5 4 2-5H4ZM14 7h6v7l-5 4 2-5h-3Z",
    "list" => "M4 6h.1M4 12h.1M4 18h.1M9 6h11M9 12h11M9 18h11",
    "checklist" => "M4 4h16v16H4ZM8 12l3 3 5-6",
    "code" => "M7 6l-5 6 5 6M17 6l5 6-5 6M14 4l-4 16",
    "callout" => "M3 4h18v13H9l-6 4ZM12 8v3m0 3h.1",
    "writing_callout" => "M4 4h16v11l-5 5H4ZM15 20v-5h5M8 9h8m-8 4h3",
    "video" => "M3 5h18v14H3zM10 9v6l5-3Z",
    "audio" => "M3 10v4m4-8v12m5-15v18m5-15v12m4-8v4",
    "gallery" => "M7 3h14v14H7ZM3 7v14h14M7 14l5-6 6 7",
    "file" => "M5 3h9l5 5v13H5ZM14 3v5h5",
    "section" => "M3 4h18v16H3ZM3 9h18",
    "container" => "M3 4v16M21 4v16M7 7h10M7 12h10M7 17h6",
    "column" => "M7 3h10v18H7Z",
    "columns" => "M3 4h18v16H3ZM12 4v16",
    "grid" => "M3 4h18v16H3ZM12 4v16M3 12h18",
    "spacer" => "M3 4h18M3 20h18M12 8v8m-3-5 3-3 3 3m-6 2 3 3 3-3",
    "hero" => "M3 4h18v16H3ZM7 9h10M7 14h5",
    "button" => "M3 7h18v10H3zM8 12h8",
    "testimonial" => "M12 3l3 6 6 1-4 5 1 6-6-3-6 3 1-6-4-5 6-1Z",
    "marketing_testimonial" => "M3 4h18v13H10l-5 4v-4H3ZM8 8h2v3l-2 2M14 8h2v3l-2 2",
    "pricing" => "M3 3h9l9 9-9 9-9-9ZM8 8h.1",
    "form" => "M5 3h14v18H5ZM9 8h6M9 12h6M9 16h3",
    "accordion" => "M4 4h16v16H4zM4 11h16M14 7h3",
    "tabs" => "M3 5h18v14H3ZM3 10h18M9 5v5",
    "live_component" => "M14 2 4 14h7l-1 8 10-12h-7Z"
  }

  def icon(assigns) do
    assigns = assign(assigns, :path, Map.get(@icons, assigns.name, "M4 4h16v16H4Z"))

    ~H"""
    <svg
      aria-hidden="true"
      width="18"
      height="18"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      stroke-width={if @name == "grip", do: "3.4", else: "1.75"}
      stroke-linecap="round"
      stroke-linejoin="round"
    >
      <path d={@path} />
    </svg>
    """
  end

  def gutter(assigns) do
    ~H"""
    <div class="bv-gutter" role="group" aria-label={@label <> " actions"}>
      <button
        type="button"
        data-bv-plus
        id={"#{@editor.id}-open-menu-#{@block["id"]}"}
        aria-label={"Insert after " <> @label}
        aria-haspopup="dialog"
        phx-value-editor_id={@editor.id}
        phx-value-id={@block["id"]}
        phx-click="block_view:menu"
      >
        <svg
          aria-hidden="true"
          width="18"
          height="18"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="1.75"
          stroke-linecap="round"
          stroke-linejoin="round"
        >
          <path d="M12 5v14M5 12h14" />
        </svg>
      </button>
      <button
        type="button"
        data-bv-grip
        data-block-handle={@sortable}
        id={"#{@editor.id}-grip-#{@block["id"]}"}
        data-label={@label}
        data-settings={@settings != []}
        aria-label={@label <> " actions"}
        aria-haspopup="menu"
        aria-expanded="false"
        aria-controls={@editor.id <> "-actions"}
        title={if @sortable, do: "Drag to move or click for actions", else: "Block actions"}
      >
        <svg
          aria-hidden="true"
          width="18"
          height="18"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          stroke-width="3.4"
          stroke-linecap="round"
          stroke-linejoin="round"
        >
          <path d="M9 5h.1M15 5h.1M9 12h.1M15 12h.1M9 19h.1M15 19h.1" />
        </svg>
      </button>
    </div>
    """
  end

  @actions [
    {"select", "Edit"},
    {"settings", "Settings"},
    {"turn", "Turn into…"},
    {"duplicate", "Duplicate"},
    {"copy", "Copy block"},
    {"cut", "Cut block"},
    {"paste", "Paste after"},
    {"up", "Move up"},
    {"down", "Move down"},
    {"move_to", "Move to…"},
    {"before", "Insert before"},
    {"plus", "Insert after"},
    {"delete", "Delete"}
  ]

  def actions(assigns) do
    assigns = assign(assigns, :actions, @actions)

    ~H"""
    <div id={@editor.id <> "-overlays"} phx-update="ignore">
      <dialog
        class="bv-action-menu bv-overlay"
        id={@editor.id <> "-actions"}
        aria-label="Block actions"
      >
        <div role="menu" aria-label="Block actions">
          <button
            :for={{action, label} <- @actions}
            type="button"
            role="menuitem"
            tabindex="-1"
            data-action={action}
          >
            <.icon name={action} />{label}
          </button>
          <button
            :for={
              {type, label} <- [
                {"text", "Paragraph"},
                {"h1", "Title"},
                {"h2", "Heading 2"},
                {"h3", "Heading 3"}
              ]
            }
            role="menuitem"
            type="button"
            tabindex="-1"
            hidden
            data-action="convert"
            data-to={type}
          >
            <.icon name={if type == "text", do: "text", else: "heading"} />{label}
          </button>
        </div>
      </dialog>
      <dialog class="bv-confirm" id={@editor.id <> "-confirm"}></dialog>
    </div>
    <p class="bv-sr-only" aria-live="polite" id={@editor.id <> "-announcement"} phx-update="ignore">
    </p>
    """
  end

  def strip(assigns) do
    ~H"""
    <div class="bv-touch-strip" role="group" aria-label={@label <> " controls"}>
      <button type="button" data-action="plus" aria-label="Insert after"><.icon name="plus" /></button>
      <button type="button" data-bv-layers aria-label="More actions"><.icon name="layers" /></button>
      <button :if={@settings != []} type="button" data-action="settings" aria-label="Settings"><.icon name="settings" /></button>
      <button type="button" data-action="duplicate" aria-label="Duplicate"><.icon name="duplicate" /></button>
      <button type="button" data-action="delete" aria-label="Delete"><.icon name="delete" /></button>
    </div>
    """
  end

  def preview_icon(assigns) do
    ~H"""
    <%= if @entry.thumbnail do %>
      <img class="bv-thumbnail" src={@entry.thumbnail} alt="" width="18" height="18" />
    <% else %>
      <.icon name={@entry.icon} />
    <% end %>
    """
  end

  def picker(assigns) do
    assigns = assign(assigns, :groups, BlockView.Metadata.picker_groups(assigns.catalog))

    ~H"""
    <dialog
      class="bv-picker bv-overlay"
      id={@editor.id <> "-menu"}
      aria-label="Insert block"
      phx-mounted={JS.ignore_attributes(["open", "data-anchored", "style"])}
    >
      <header>
        <h3>Insert block</h3>
        <BlockView.Toolbar.upload_action
          :if={assigns[:upload] && @editor.panel == :menu}
          editor_id={@editor.id}
          after_id={@editor.selected_id}
        />
        <button type="button" data-dismiss aria-label="Close"><.icon name="close" /></button>
      </header>
      <div class="bv-search-field">
        <.icon name="search" />
        <input
          type="search"
          role="combobox"
          aria-label="Search blocks"
          placeholder="Search blocks"
          autocomplete="off"
          aria-expanded="true"
          aria-autocomplete="list"
          aria-controls={@editor.id <> "-options"}
          id={@editor.id <> "-query"}
        />
      </div>
      <div class="bv-picker-body">
        <div class="bv-categories" role="group" aria-label="Categories">
          <button type="button" data-category="" aria-pressed="true">
            All blocks <span>{length(@catalog)}</span>
          </button>
          <button
            :for={{group, entries} <- @groups}
            type="button"
            data-category={group}
            aria-pressed="false"
          >
            {group}<span>{length(entries)}</span>
          </button>
        </div>
        <div class="bv-options" id={@editor.id <> "-options"} role="listbox" aria-label="Blocks">
          <div :for={{group, entries} <- @groups} role="group" aria-label={group} data-group={group}>
            <strong>{group}</strong>
            <button
              :for={entry <- entries}
              role="option"
              tabindex="-1"
              type="button"
              aria-selected="false"
              id={"#{@editor.id}-option-#{entry.type}"}
              aria-label={entry.label}
              phx-click="block_view:insert"
              phx-value-editor_id={@editor.id}
              phx-value-type={entry.type}
              phx-value-after_id={if @editor.panel == :menu, do: @editor.selected_id}
              phx-value-before_id={if @editor.panel == :menu_before, do: @editor.selected_id}
            >
              <.preview_icon entry={entry} />
              <span>{entry.label}<small>{entry.description}</small></span>
            </button>
          </div>
          <p role="status" hidden>No matching blocks</p>
        </div>
      </div>
    </dialog>
    """
  end

  def inspector(assigns) do
    ~H"""
    <dialog
      class="bv-inspector bv-overlay"
      id={"#{@editor.id}-settings-#{@block["id"]}"}
      aria-label="Block settings"
      phx-mounted={JS.ignore_attributes(["open"])}
    >
      <header>
        <.icon name={@block["type"]} /><h3>{@label}</h3>
        <button type="button" data-dismiss aria-label="Close"><.icon name="close" /></button>
      </header>
      <form phx-submit="block_view:update" phx-value-id={@block["id"]} phx-no-unused-field>
        <input type="hidden" name="editor_id" value={@editor.id} />
        <input type="hidden" name="apply" value="true" />
        <h4>Properties</h4>
        <%= if @block["type"] == "image" and Map.has_key?(@block["attrs"], "alt") and Map.has_key?(@block["attrs"], "caption") do %>
          <label :for={{key, label} <- [{"alt", "Alt text"}, {"caption", "Caption"}]}>
            {label}
            <input type="text" name={"attrs[#{key}]"} value={@block["attrs"][key]} />
          </label>
        <% end %>
        <label :for={field <- @settings}>
          {field.label}
          <select
            name={"attrs[#{field.key}]"}
            aria-invalid={to_string(Map.has_key?(@editor.errors, field.key))}
            aria-describedby={
              if Map.has_key?(@editor.errors, field.key), do: "#{@editor.id}-error-#{field.key}"
            }
          >
            <option
              :for={{label, value} <- field.options}
              value={value}
              selected={@block["attrs"][field.key] == value}
            >
              {label}
            </option>
          </select>
          <span
            :if={error = @editor.errors[field.key]}
            id={"#{@editor.id}-error-#{field.key}"}
            role="alert"
          >{error}</span>
        </label>
        <footer>
          <button type="reset">Reset</button>
          <button type="button" data-dismiss>Cancel</button>
          <button type="submit">Apply</button>
        </footer>
      </form>
    </dialog>
    """
  end
end
