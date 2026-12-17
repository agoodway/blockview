defmodule DemoWeb.MediaFixtureLive do
  use DemoWeb, :live_view
  alias BlockView.{Editor, Media}

  defmodule Adapter do
    @behaviour BlockView.Media
    def options(_), do: [accept: ~w(.png .pdf)]
    def authorize(_, _, _), do: :ok
    def resolve(_, _), do: %{}

    def upload(file, context) do
      kind = if file.mime == "application/pdf", do: :file, else: :image
      {:ok, %{kind: kind, source: {:url, "https://example.org/#{context.editor_id}/#{kind}"}}}
    end
  end

  @impl true
  def mount(_, _, socket) do
    registry = Demo.Catalog.writing_registry()
    photo = %{"type" => "image", "id" => "photo", "attrs" => BlockView.Blocks.Image.defaults()}
    doc = Map.update!(Demo.Journal.excerpt("left"), "blocks", &(&1 ++ [photo]))

    editors =
      Map.new(~w(left right), fn id -> {id, %{Editor.new(id, doc, registry) | mode: :edit}} end)

    {:ok,
     assign(socket,
       page_title: "Media pair",
       editors: editors,
       generation: make_ref(),
       pending: %{}
     )}
  end

  @impl true
  def handle_event("block_view:" <> _ = event, %{"editor_id" => id} = params, socket) do
    {:noreply,
     update(
       socket,
       :editors,
       &Map.update!(&1, id, fn editor -> Editor.handle(editor, event, params) end)
     )}
  end

  def handle_event("finish", %{"id" => id}, socket) do
    {request, pending} = Map.pop!(socket.assigns.pending, id)
    {generation, token, target, asset} = request
    editor = socket.assigns.editors[id]

    {outcome, editor} =
      with true <- generation == socket.assigns.generation,
           {:ok, commands} <- Media.Target.commands(target, editor, generation, asset),
           %{errors: errors} = next when map_size(errors) == 0 <-
             Editor.transact(editor, commands) do
        {:ok, next}
      else
        _ -> {{:error, :stale}, editor}
      end

    send_update(Media.Picker, id: "bv-media-" <> id, result: {token, outcome})

    {:noreply,
     assign(socket, pending: pending, editors: Map.put(socket.assigns.editors, id, editor))}
  end

  @impl true
  def handle_info({:block_view_media, id, generation, token, target, asset}, socket) do
    {:noreply, update(socket, :pending, &Map.put(&1, id, {generation, token, target, asset}))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace pair">
      <section :for={{id, editor} <- @editors} class="sheet">
        <BlockView.editor
          editor={editor}
          media={
            Media.new(Adapter, %{
              actor: :test,
              document_id: id,
              editor_id: id,
              generation: @generation
            })
          }
        />
        <button :if={@pending[id]} phx-click="finish" phx-value-id={id}>Finish {id}</button>
      </section>
    </main>
    """
  end
end
