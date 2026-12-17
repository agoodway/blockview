defmodule DemoWeb.AppearanceLive do
  use DemoWeb, :live_view
  alias BlockView.Editor

  @impl true
  def mount(_, _, socket) do
    registry = Map.take(Demo.Catalog.registry(), ~w(heading text))

    blocks =
      for {id, type, text} <- [
            {"title", "heading", "A morning on the coast"},
            {"note", "text", "We reached the lighthouse just as the fog lifted."}
          ] do
        attrs = Map.fetch!(registry, type).defaults()
        %{"id" => id, "type" => type, "attrs" => Map.put(attrs, "content", text)}
      end

    editor =
      Editor.new("journal", %{"version" => 1, "blocks" => blocks}, registry)
      |> Editor.handle("block_view:toggle", %{"editor_id" => "journal"})

    {:ok, assign(socket, editor: editor, look: "dark", page_title: "Appearance")}
  end

  @impl true
  def handle_event("look", %{"look" => look}, socket)
      when look in ~w(light dark classic minimal custom) do
    {:noreply, assign(socket, :look, look)}
  end

  def handle_event("block_view:" <> _ = event, params, socket) do
    {:noreply, update(socket, :editor, &Editor.handle(&1, event, params))}
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace appearance" data-look={@look}>
      <header class="masthead">
        <h1>Appearance</h1>
        <div role="group" aria-label="Editor style">
          <button
            :for={
              {value, label} <- [
                {"light", "Light"},
                {"dark", "Dark"},
                {"classic", "Classic"},
                {"minimal", "No toolbar"},
                {"custom", "Custom HEEx"}
              ]
            }
            type="button"
            phx-click="look"
            phx-value-look={value}
            aria-pressed={to_string(@look == value)}
          >{label}</button>
        </div>
        <button
          :if={@look == "minimal"}
          type="button"
          phx-click="block_view:toggle"
          phx-value-editor_id={@editor.id}
        >
          {if @editor.mode == :edit, do: "View", else: "Edit"}
        </button>
      </header>
      <div class="sheet" id={"appearance-#{if @look in ~w(light dark), do: "margin", else: @look}"}>
        <BlockView.editor
          :if={@look in ~w(light dark)}
          editor={@editor}
          theme={@look}
          on_toggle_theme={
            JS.push("look", value: %{look: if(@look == "light", do: "dark", else: "light")})
          }
          sortable
        />
        <BlockView.editor :if={@look == "minimal"} editor={@editor} show_toolbar={false} sortable />
        <BlockView.editor
          :if={@look == "classic"}
          editor={@editor}
          margin={false}
          root_hook="BlockViewFocus"
          sortable
        />
        <.journal :if={@look == "custom"} editor={@editor} />
      </div>
      <footer>
        Try each style on the same draft. Reload to reset.
        <.link href={~p"/editor"}>Main editor</.link>
      </footer>
    </main>
    """
  end

  defp journal(assigns) do
    ~H"""
    <BlockView.editor editor={@editor} headless root_hook="BlockViewFocus" label="Field journal">
      <:toolbar :let={bar}>
        <div class="journal-tools" role="group" aria-label="Journal controls">
          <strong>Field journal</strong>
          <button type="button" phx-click="block_view:toggle" phx-value-editor_id={bar.editor.id}>
            {if bar.editing, do: "Read", else: "Write"}
          </button>
          <button
            :if={bar.editing}
            id={"bv-add-#{bar.editor.id}"}
            type="button"
            aria-expanded={to_string(bar.editor.panel == :menu && is_nil(bar.editor.selected_id))}
            phx-click="block_view:menu"
            phx-value-editor_id={bar.editor.id}
          >Append</button>
        </div>
      </:toolbar>
      <:row_actions :let={row}>
        <div class="journal-tools" role="group" aria-label={row.label <> " tools"}>
          <button
            type="button"
            phx-click="block_view:select"
            phx-value-editor_id={row.editor.id}
            phx-value-id={row.block["id"]}
          >Revise {String.downcase(row.label)}</button>
          <button
            :for={{dir, disabled} <- [{"up", row.first}, {"down", row.last}]}
            type="button"
            disabled={disabled}
            phx-click="block_view:move"
            phx-value-editor_id={row.editor.id}
            phx-value-id={row.block["id"]}
            data-bv-move={dir}
            phx-value-direction={dir}
          >Move {dir}</button>
          <button
            :if={row.settings != []}
            type="button"
            id={"#{row.editor.id}-open-settings-#{row.block["id"]}"}
            aria-expanded={to_string(row.selected && row.editor.panel == :settings)}
            phx-click="block_view:settings"
            phx-value-editor_id={row.editor.id}
            phx-value-id={row.block["id"]}
          >Format</button>
          <button
            type="button"
            id={"#{row.editor.id}-open-menu-#{row.block["id"]}"}
            aria-expanded={to_string(row.selected && row.editor.panel == :menu)}
            phx-click="block_view:menu"
            phx-value-editor_id={row.editor.id}
            phx-value-id={row.block["id"]}
          >Add below</button>
        </div>
      </:row_actions>
      <:menu :let={menu}>
        <button
          :for={{type, label} <- menu.entries}
          type="button"
          phx-click="block_view:insert"
          phx-value-editor_id={menu.editor.id}
          phx-value-after_id={menu.after_id}
          phx-value-before_id={menu.before_id}
          phx-value-type={type}
          phx-keydown={menu.close}
          phx-key="Escape"
        >New {String.downcase(label)}</button>
        <button type="button" phx-click={menu.close} phx-keydown={menu.close} phx-key="Escape">Cancel</button>
      </:menu>
      <:settings :let={panel}>
        <label :for={field <- panel.settings}>
          Heading {String.downcase(field.label)}
          <select name={"attrs[#{field.key}]"} phx-keydown={panel.close} phx-key="Escape">
            {Phoenix.HTML.Form.options_for_select(field.options, panel.block["attrs"][field.key])}
          </select>
        </label>
        <button type="button" phx-click={panel.close} phx-keydown={panel.close} phx-key="Escape">Done</button>
      </:settings>
    </BlockView.editor>
    """
  end
end
