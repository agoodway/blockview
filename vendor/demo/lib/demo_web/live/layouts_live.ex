defmodule DemoWeb.LayoutsLive do
  use DemoWeb, :live_view
  alias BlockView.{Document, Editor, Slots}
  alias Demo.{Catalog, Documents, Landing}
  alias BlockView.Layouts.Controls
  alias Phoenix.LiveView.JS

  @impl true
  def mount(params, session, socket) do
    landing = params["id"] == "landing"
    registry = if landing, do: Landing.registry(), else: Catalog.registry()
    can_edit = Map.get(session, "can_edit", true) == true
    key = {:layouts, Map.get(params, "id", "sample")}

    initial = fn -> if landing, do: Landing.seed(registry), else: seed(registry) end

    {editor, saved} =
      case Documents.load(key, registry, initial) do
        {:ok, document, bytes} ->
          editor = Editor.new("page", document, registry)
          editor = if landing and can_edit, do: %{editor | mode: :edit}, else: editor
          {editor, bytes}

        {:error, _} ->
          {nil, nil}
      end

    {:ok,
     assign(socket,
       editor: editor,
       key: key,
       saved: saved,
       can_edit: can_edit,
       landing: landing,
       preview: if(!can_edit, do: "desktop"),
       restore_preview_focus: false,
       status: nil,
       page_title: "Page layouts"
     )}
  end

  @impl true
  def handle_event("preview", %{"device" => device}, socket)
      when device in ~w(desktop tablet phone),
      do: {:noreply, assign(socket, preview: device)}

  def handle_event(_, _, %{assigns: %{editor: nil}} = socket), do: {:noreply, socket}

  def handle_event("block_view_response", params, socket) do
    document = socket.assigns.editor.document

    documents =
      cond do
        socket.assigns.preview -> %{"preview" => document}
        socket.assigns.landing -> %{"page" => document}
        true -> %{"page" => document, "preview" => document}
      end

    DemoWeb.Responses.submit(socket, params, documents)
  end

  def handle_event(_, _, %{assigns: %{can_edit: false}} = socket), do: {:noreply, socket}

  def handle_event("preview", %{"device" => "exit"}, socket),
    do: {:noreply, assign(socket, preview: nil, restore_preview_focus: true)}

  def handle_event("dismiss", _, socket) do
    {:noreply,
     assign(socket, editor: BlockView.Editor.Selection.single(socket.assigns.editor, nil))}
  end

  def handle_event("block_view:" <> _ = event, params, socket) do
    editor = Editor.handle(socket.assigns.editor, event, params)

    status =
      if event in ["block_view:move", "block_view:move_to"] && editor.errors == %{} do
        if entry = Document.locate(editor.document, params["id"]),
          do: "Moved to position #{entry.index + 1}"
      end

    {:noreply, assign(socket, editor: editor, status: status)}
  end

  def handle_event("save", _, socket) do
    case Documents.save(socket.assigns.key, socket.assigns.editor, socket.assigns.saved) do
      {:ok, bytes} ->
        {:noreply,
         assign(socket,
           saved: bytes,
           status: "Saved",
           editor: Editor.mark_saved(socket.assigns.editor)
         )}

      {:error, :conflict} ->
        {:noreply, assign(socket, status: "A newer version exists. Your draft is unsaved.")}

      {:error, _} ->
        {:noreply, assign(socket, status: "Unable to save")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main
      class={if @landing || @preview, do: "open-layouts", else: "workspace"}
      data-bv={@landing || !is_nil(@preview)}
    >
      <p :if={!@editor} role="alert">Unable to load this page.</p>
      <%= cond do %>
        <% @preview && @editor -> %>
          <.preview_controls device={@preview} exit={@can_edit} />
          <section aria-label="Live preview" class="layout-device" data-device={@preview}>
            <div class={if @landing, do: "north-page", else: "layout-reading"}>
              <.brand :if={@landing} prefix="preview" />
              <BlockView.render id="preview" document={@editor.document} registry={@editor.registry} />
            </div>
          </section>
        <% @landing && @editor -> %>
          <.landing editor={@editor} status={@status} restore_preview_focus={@restore_preview_focus} />
        <% @editor -> %>
          <header class="masthead">
            <h1>Page layouts</h1>
            <a href="/layouts/landing">Northbound landing page</a>
            <nav aria-label="Page">
              <span role="status">{@status}</span>
              <button :if={@can_edit} id="save" phx-click="save" disabled={@editor.errors != %{}}>Save</button>
              <button
                id="preview-open"
                phx-click="preview"
                phx-mounted={if @restore_preview_focus, do: JS.focus()}
                phx-value-device="desktop"
              >Preview</button>
            </nav>
          </header>
          <div :if={@can_edit} class="sheet">
            <Controls.breadcrumbs :if={@editor.selected_id} editor={@editor} />
            <BlockView.editor editor={@editor} sortable={true} />
          </div>
          <section aria-label="Live preview">
            <h2>Live preview</h2>
            <div class="sheet">
              <BlockView.render id="preview" document={@editor.document} registry={@editor.registry} />
            </div>
          </section>
          <footer>Reload to see the last save. Pages are cleared when the demo restarts.</footer>
        <% true -> %>
      <% end %>
      <DemoWeb.Responses.receipt message={assigns[:receipt]} />
    </main>
    """
  end

  def preview_controls(assigns) do
    ~H"""
    <header class="layout-bar layout-preview-bar">
      <div role="group" aria-label="Preview width">
        <button
          :for={device <- ~w(desktop tablet phone)}
          type="button"
          id={"preview-#{device}"}
          phx-click="preview"
          phx-value-device={device}
          aria-pressed={to_string(@device == device)}
        >
          {String.capitalize(device)}
        </button>
      </div>
      <button
        :if={@exit}
        id="preview-exit"
        phx-click="preview"
        phx-value-device="exit"
        phx-mounted={JS.focus()}
        phx-window-keydown={JS.push("preview", value: %{device: "exit"})}
        phx-key="Escape"
      >Exit preview</button>
    </header>
    """
  end

  defp landing(assigns) do
    assigns =
      assign(
        assigns,
        :entry,
        Document.locate(assigns.editor.document, assigns.editor.selected_id)
      )

    ~H"""
    <header class="layout-bar">
      <Controls.breadcrumbs :if={@entry} editor={@editor} />
      <a :if={!@entry} href="/layouts">Page layouts  / <strong>Northbound</strong></a>
      <div class="layout-tools">
        <button
          phx-click="block_view:undo"
          phx-value-editor_id="page"
          disabled={@editor.history.past == []}
        >Undo</button>
        <button
          phx-click="block_view:redo"
          phx-value-editor_id="page"
          disabled={@editor.history.future == []}
        >Redo</button>
        <span role="status">{@status || if Editor.dirty?(@editor), do: "Unsaved", else: "Saved"}</span>
        <button id="save" phx-click="save" disabled={@editor.errors != %{}}>Save</button>
        <button
          id="preview-open"
          phx-click="preview"
          phx-mounted={if @restore_preview_focus, do: JS.focus()}
          phx-value-device="desktop"
          class="layout-primary"
        >Preview</button>
      </div>
    </header>
    <div class="layout-work" id="landing-work" phx-hook="BlockViewLayoutCanvas">
      <div class="north-page">
        <.brand prefix="page" />
        <BlockView.editor editor={@editor} sortable={true} headless={true}>
          <:row_actions :let={row}>
            <div class="bv-actions">
              <button
                type="button"
                data-block-handle
                id={"grip-#{row.block["id"]}"}
                aria-label={"Edit #{String.downcase(row.label)}"}
                aria-pressed={to_string(row.selected)}
                phx-click="block_view:select"
                phx-value-editor_id="page"
                phx-value-id={row.block["id"]}
              >
                <svg aria-hidden="true" width="18" height="18" viewBox="0 0 24 24" fill="currentColor">
                  <circle
                    :for={{x, y} <- [{9, 5}, {15, 5}, {9, 12}, {15, 12}, {9, 19}, {15, 19}]}
                    cx={x}
                    cy={y}
                    r="1.75"
                  />
                </svg>
              </button>
            </div>
          </:row_actions>
        </BlockView.editor>
        <button
          :if={@editor.document["blocks"] == []}
          phx-click="block_view:insert"
          phx-value-editor_id="page"
          phx-value-type="section"
        >Add section</button>
      </div>
      <.inspector :if={@entry} entry={@entry} editor={@editor} />
    </div>
    """
  end

  defp brand(assigns) do
    ~H"""
    <nav class="north-brand" aria-label="Northbound">
      <strong>
        <svg
          aria-hidden="true"
          viewBox="0 0 24 24"
          width="18"
          height="18"
          fill="none"
          stroke="currentColor"
          stroke-width="1.75"
          stroke-linejoin="round"
        >
          <path d="M2 7l10-5 10 5-10 5ZM2 12l10 5 10-5M2 17l10 5 10-5" />
        </svg>
        Northbound
      </strong>
      <a href={"##{@prefix}-content-islands"}>Field guides</a>
      <a class="north-link" data-style="border" href={"##{@prefix}-content-plans"}>Join</a>
    </nav>
    """
  end

  defp inspector(assigns) do
    %{entry: entry, editor: editor} = assigns
    block = entry.block
    mod = editor.registry[block["type"]]

    assigns =
      assign(assigns,
        block: block,
        label: mod.metadata().label,
        fields: if(function_exported?(mod, :settings, 0), do: mod.settings(), else: []),
        slots: Slots.definitions(mod),
        destinations: Controls.destinations(editor, block, true),
        count: length(get_in(editor.document, entry.path))
      )

    ~H"""
    <aside class="layout-inspector" id={"inspect-#{@block["id"]}"} aria-label="Block inspector">
      <header>
        <strong>{@label}</strong>
        <button
          phx-click={JS.push("dismiss") |> JS.focus(to: "#grip-#{@block["id"]}")}
          aria-label="Close inspector"
        >×</button>
      </header>
      <form
        :if={@fields != []}
        id={"properties-#{@block["id"]}"}
        phx-submit="block_view:update"
        phx-value-id={@block["id"]}
      >
        <input type="hidden" name="editor_id" value="page" />
        <strong>Properties</strong>
        <label :for={field <- @fields}>
          {field.label}
          <select name={"attrs[#{field.key}]"}>
            <option
              :for={{label, value} <- field.options}
              value={value}
              selected={@block["attrs"][field.key] == value}
            >
              {label}
            </option>
          </select>
        </label>
        <div>
          <button type="reset">Reset</button>
          <button class="layout-primary">Apply</button>
        </div>
      </form>
      <form id={"move-#{@block["id"]}"} phx-submit="block_view:move_to" phx-value-id={@block["id"]}>
        <input type="hidden" name="editor_id" value={@editor.id} />
        <strong>Move {@label}</strong>
        <div>
          <button
            :for={direction <- ~w(up down)}
            type="button"
            phx-click="block_view:move"
            phx-value-id={@block["id"]}
            phx-value-editor_id="page"
            phx-value-direction={direction}
            disabled={if direction == "up", do: @entry.index == 0, else: @entry.index + 1 == @count}
          >
            Move {direction}
          </button>
        </div>
        <label>
          Destination
          <select name="destination">
            <option
              :for={{path, value} <- @destinations}
              value={value}
              selected={value == destination(@entry.parent)}
            >
              {path}
            </option>
          </select>
        </label>
        <label>
          Position <input name="position" type="number" min="1" placeholder="Last" />
        </label>
        <button class="layout-primary">Move here</button>
      </form>
      <Controls.add
        :for={{name, rule} <- @slots}
        :if={@entry.depth < Document.max_depth()}
        name={name}
        rule={rule}
        parent={@block}
        editor={@editor}
      />
      <button phx-click="block_view:duplicate" phx-value-id={@block["id"]} phx-value-editor_id="page">Duplicate</button>
      <button phx-click="block_view:delete" phx-value-id={@block["id"]} phx-value-editor_id="page">Delete</button>
    </aside>
    """
  end

  defp destination(:root), do: "root"
  defp destination({id, slot}), do: "#{id}:#{slot}"

  defp seed(registry) do
    block = fn type, id, slots ->
      %{"id" => id, "type" => type, "attrs" => registry[type].defaults(), "slots" => slots}
    end

    text = fn id, content ->
      %{"id" => id, "type" => "text", "attrs" => %{"content" => content}}
    end

    left = block.("column", "left", %{"content" => [text.("morning", "Walk the tidal flats.")]})

    right =
      block.("column", "right", %{
        "content" => [text.("evening", "Watch the sunset from the pier.")]
      })

    columns = block.("columns", "schedule", %{"columns" => [left, right]})

    heading = %{
      "id" => "title",
      "type" => "heading",
      "attrs" => Map.put(registry["heading"].defaults(), "content", "A day on the coast")
    }

    section = block.("section", "trip", %{"content" => [heading, columns]})
    %{"version" => 2, "blocks" => [section]}
  end
end
