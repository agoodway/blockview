defmodule DemoWeb.WritingGalleryLive do
  use DemoWeb, :live_view
  alias BlockView.{Codec, Editor}
  alias Demo.{Catalog, WritingGallery}

  @impl true
  def mount(_params, _session, socket) do
    registry = Catalog.registry()
    {:ok, document} = Codec.load(WritingGallery.document(), registry)
    {:ok, assign(socket, editor: Editor.new("writing", document, registry))}
  end

  @impl true
  def handle_event("block_view_response", params, socket) do
    documents = %{"writing" => socket.assigns.editor.document}
    DemoWeb.Responses.submit(socket, params, documents)
  end

  @impl true
  def handle_event("block_view:" <> _ = event, params, socket) do
    {:noreply, update(socket, :editor, &Editor.handle(&1, event, params))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace">
      <header class="masthead">
        <h1>Writing and marketing blocks</h1>
        <p>Edit the examples or add a block. Reload to reset the page.</p>
      </header>
      <div class="sheet">
        <BlockView.editor editor={@editor} />
      </div>
      <DemoWeb.Responses.receipt message={assigns[:receipt]} />
    </main>
    """
  end
end
