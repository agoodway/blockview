defmodule BlockView.Controls do
  @moduledoc false
  use Phoenix.Component
  alias Phoenix.LiveView.JS

  defp tuple({_, _} = pair), do: pair
  defp tuple(entry), do: {entry.type, entry.label}

  defp matches?({type, label}, query) do
    BlockView.Metadata.matches?(
      %{type: type, label: label, category: "", description: "", keywords: []},
      query
    )
  end

  defp matches?(entry, query), do: BlockView.Metadata.matches?(entry, query)

  def menu(assigns) do
    matches = Enum.filter(assigns.entries, &matches?(&1, assigns.query))

    anchor = assigns.after_id || assigns[:before_id]

    {id, trigger} =
      if anchor do
        {"#{assigns.editor_id}-menu-#{anchor}", "#{assigns.editor_id}-open-menu-#{anchor}"}
      else
        {"#{assigns.editor_id}-menu", "bv-add-#{assigns.editor_id}"}
      end

    assigns =
      assigns
      |> assign_new(:before_id, fn -> nil end)
      |> assign_new(:menu, fn -> [] end)
      |> assign(
        entries: Enum.map(assigns.entries, &tuple/1),
        matches: Enum.map(matches, &tuple/1),
        id: id,
        close: close_panel(assigns.editor_id, trigger)
      )

    ~H"""
    <section id={@id} class="bv-panel" aria-label="Choose a block" phx-mounted={JS.focus_first()}>
      <%= if @menu != [] do %>
        {render_slot(@menu, %{
          editor: @editor,
          entries: @entries,
          matches: @matches,
          query: @query,
          after_id: @after_id,
          before_id: @before_id,
          close: @close
        })}
      <% else %>
        <BlockView.Toolbar.upload_action
          :if={assigns[:upload] && !@before_id}
          editor_id={@editor_id}
          after_id={@after_id}
        />
        <div class="bv-search">
          <form
            id={"#{@editor_id}-search"}
            phx-change="block_view:search"
            phx-submit="block_view:search"
          >
            <input type="hidden" name="editor_id" value={@editor_id} />
            <input
              type="text"
              role="searchbox"
              inputmode="search"
              name="query"
              aria-label="Search blocks"
              placeholder="Search blocks"
              value={@query}
              phx-keydown={@close}
              phx-key="Escape"
              id={"#{@editor_id}-query"}
            />
          </form>
          <.close close={@close} />
        </div>
        <button
          :for={{type, label} <- @matches}
          type="button"
          phx-click="block_view:insert"
          phx-value-editor_id={@editor_id}
          phx-value-after_id={@after_id}
          phx-value-before_id={@before_id}
          phx-value-type={type}
          phx-keydown={@close}
          phx-key="Escape"
        >
          {label}
        </button>
        <span role="status" class={@matches != [] && "bv-sr-only"}>
          {if @matches == [], do: "No matching blocks", else: "Matching blocks: #{length(@matches)}"}
        </span>
      <% end %>
    </section>
    """
  end

  def settings(assigns) do
    trigger = "#{assigns.editor_id}-open-settings-#{assigns.block["id"]}"

    assigns =
      assigns
      |> assign_new(:settings_slot, fn -> [] end)
      |> assign(:close, close_panel(assigns.editor_id, trigger))

    ~H"""
    <form
      class="bv-settings"
      aria-label="Block settings"
      phx-value-id={@block["id"]}
      id={"#{@editor_id}-settings-#{@block["id"]}"}
      phx-mounted={JS.focus_first()}
      phx-change="block_view:update"
      phx-no-unused-field
      phx-submit={@close}
    >
      <input type="hidden" name="editor_id" value={@editor_id} />
      <%= if @settings_slot != [] do %>
        {render_slot(@settings_slot, %{
          editor: @editor,
          block: @block,
          settings: @settings,
          close: @close
        })}
      <% else %>
        <label :for={field <- @settings}>
          {field.label}
          <select name={"attrs[#{field.key}]"} phx-keydown={@close} phx-key="Escape">
            <option
              :for={{label, value} <- field.options}
              value={value}
              selected={@block["attrs"][field.key] == value}
            >
              {label}
            </option>
          </select>
        </label>
        <.close close={@close} />
      <% end %>
    </form>
    """
  end

  defp close_panel(editor_id, trigger) do
    JS.push("block_view:close", value: %{editor_id: editor_id})
    |> JS.focus(to: ~s([id="#{trigger}"]))
  end

  defp close(assigns) do
    ~H"""
    <button type="button" phx-click={@close} phx-keydown={@close} phx-key="Escape">Close</button>
    """
  end
end
