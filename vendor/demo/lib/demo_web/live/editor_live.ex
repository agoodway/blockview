defmodule DemoWeb.EditorLive do
  use DemoWeb, :live_view
  alias BlockView.{Editor, Media}
  alias Demo.Media.Disk
  alias Demo.{Catalog, Documents, Journal}

  @impl true
  def mount(params, session, socket) do
    socket = assign(socket, can_edit: Map.get(session, "can_edit", true) == true, status: nil)
    registry = Catalog.writing_registry()

    case socket.assigns.live_action do
      :editor ->
        id = Map.get(params, "id", "main")

        {editor, saved} =
          case Documents.load(id, registry) do
            {:ok, document, bytes} -> {Editor.new("main", document, registry), bytes}
            {:error, _} -> {nil, nil}
          end

        media =
          if socket.assigns.can_edit do
            Media.new(Disk, %{
              actor: :editor,
              document_id: id,
              editor_id: "main",
              generation: make_ref()
            })
          end

        {:ok,
         assign(socket,
           page_title: "Editor",
           document_id: id,
           editor: editor,
           saved: saved,
           media: media,
           completed: MapSet.new()
         )}

      :pair ->
        editors =
          for id <- ~w(left right) do
            editor = Editor.new(id, Journal.excerpt(id), registry)
            if socket.assigns.can_edit, do: %{editor | mode: :edit}, else: editor
          end

        {:ok, assign(socket, page_title: "Two editors", editors: editors)}
    end
  end

  @impl true
  def handle_event(_, _, %{assigns: %{editor: nil}} = socket), do: {:noreply, socket}

  def handle_event("block_view_response", params, socket) do
    documents =
      if socket.assigns.live_action == :pair,
        do: Map.new(socket.assigns.editors, &{&1.id, &1.document}),
        else: %{"main" => socket.assigns.editor.document}

    DemoWeb.Responses.submit(socket, params, documents)
  end

  def handle_event(_, _, %{assigns: %{can_edit: false}} = socket), do: {:noreply, socket}

  def handle_event("block_view:" <> _ = event, params, socket) do
    case socket.assigns.live_action do
      :editor ->
        editor = Editor.handle(socket.assigns.editor, event, params)
        {:noreply, assign(socket, editor: editor, status: nil)}

      :pair ->
        {:noreply,
         update(socket, :editors, fn editors ->
           Enum.map(editors, fn editor ->
             if editor.id == params["editor_id"],
               do: Editor.handle(editor, event, params),
               else: editor
           end)
         end)}
    end
  end

  def handle_event("save", _, %{assigns: %{live_action: :editor}} = socket) do
    case Documents.save(socket.assigns.document_id, socket.assigns.editor, socket.assigns.saved) do
      {:ok, bytes} ->
        {:noreply,
         assign(socket,
           saved: bytes,
           editor: Editor.mark_saved(socket.assigns.editor),
           status: "Saved"
         )}

      {:error, :conflict} ->
        {:noreply, assign(socket, status: "A newer version exists. Your draft is unsaved.")}

      {:error, _} ->
        {:noreply, assign(socket, status: "Unable to save")}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def handle_info(
        {:block_view_media, "main", generation, request, target, asset},
        %{
          assigns:
            %{
              can_edit: true,
              media: %{context: %{generation: generation} = context},
              editor: editor
            } = a
        } = socket
      ) do
    if MapSet.member?(a.completed, request) do
      {:noreply, socket}
    else
      socket = assign(socket, completed: MapSet.put(a.completed, request))

      {result, socket} =
        with %{source: {:asset, id}} <- asset,
             :ok <- Disk.authorize(context, :attach, id),
             {:ok, commands} <- Media.Target.commands(target, editor, generation, asset),
             true <- editor.errors == %{},
             %{errors: errors} = next when map_size(errors) == 0 <-
               Editor.transact(editor, commands) do
          {:ok, assign(socket, editor: next, status: nil)}
        else
          {:error, _} = error -> {error, socket}
          _ -> {{:error, :invalid}, socket}
        end

      send_update(Media.Picker, id: "bv-media-main", result: {request, result})
      {:noreply, socket}
    end
  end

  def handle_info({:block_view_media, _, _, _, _, _}, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <main class={["workspace", "editor-workspace", @live_action == :pair && "pair"]}>
      <header class="masthead">
        <h1>{if @live_action == :pair, do: "Two editors", else: "BlockView"}</h1>
        <.link href={~p"/playground"}>Playground</.link>
        <nav :if={@live_action == :editor && @can_edit} aria-label="Document">
          <span role="status">{@status ||
            if(@editor && Editor.dirty?(@editor), do: "Unsaved changes")}</span>
          <.link
            href={~p"/preview/#{@document_id}"}
            target="_blank"
            rel="noopener"
            title="Open the last saved version"
          >Preview<span aria-hidden="true"> ↗</span></.link>
          <button
            id="save"
            phx-click="save"
            disabled={is_nil(@editor) or @editor.errors != %{} or !Editor.dirty?(@editor)}
          >
            Save
          </button>
        </nav>
      </header>
      <%= if @live_action == :pair do %>
        <div class="columns">
          <.sheet :for={editor <- @editors} editor={editor} can_edit={@can_edit} />
        </div>
      <% else %>
        <.sheet
          :if={@editor}
          editor={@editor}
          can_edit={@can_edit}
          media={@media}
          media_urls={Disk.urls(@editor.document, @document_id)}
        />
        <p :if={!@editor} role="alert">Unable to load this document. The original is unchanged.</p>
        <footer>
          Preview shows the last save. Documents reset on restart. Files stay on disk and are public by link.
        </footer>
      <% end %>
      <DemoWeb.Responses.receipt message={assigns[:receipt]} />
    </main>
    """
  end

  attr :editor, :map, required: true
  attr :can_edit, :boolean, required: true
  attr :media, :map, default: nil
  attr :media_urls, :map, default: %{}

  defp sheet(assigns) do
    ~H"""
    <section id={"sheet-#{@editor.id}"} class="sheet" aria-label={@editor.id}>
      <%= if @can_edit do %>
        <BlockView.editor
          editor={@editor}
          sortable={true}
          media={@media}
          media_urls={@media_urls}
          label={"#{String.capitalize(@editor.id)} editor"}
        />
      <% else %>
        <BlockView.render
          media_urls={@media_urls}
          id={@editor.id}
          document={@editor.document}
          registry={@editor.registry}
        />
      <% end %>
    </section>
    """
  end
end
