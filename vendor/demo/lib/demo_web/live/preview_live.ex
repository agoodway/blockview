defmodule DemoWeb.PreviewLive do
  use DemoWeb, :live_view
  alias Demo.{Catalog, Documents}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    registry = Catalog.writing_registry()

    document =
      case Documents.load(id, registry) do
        {:ok, document, _bytes} -> document
        {:error, _} -> nil
      end

    {:ok,
     assign(socket,
       page_title: "Preview",
       document_id: id,
       document: document,
       media_urls: if(document, do: Demo.Media.Disk.urls(document, id), else: %{}),
       registry: registry
     )}
  end

  @impl true
  def handle_event("block_view_response", params, socket) do
    documents = %{"preview" => socket.assigns.document}
    DemoWeb.Responses.submit(socket, params, documents)
  end

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace">
      <header class="masthead">
        <.link href={~p"/editor/#{@document_id}"}>← Back to editor</.link>
        <span>Saved preview</span>
      </header>
      <article class="sheet">
        <p :if={@document && @document["blocks"] == []}>
          No saved blocks yet. Add a block and save the document to preview it here.
        </p>
        <BlockView.render
          :if={@document}
          id="preview"
          media_urls={@media_urls}
          document={@document}
          registry={@registry}
        />
        <p :if={!@document} role="alert">Unable to load this document.</p>
      </article>
      <DemoWeb.Responses.receipt message={assigns[:receipt]} />
    </main>
    """
  end
end
