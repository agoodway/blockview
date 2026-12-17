defmodule DemoWeb.PublishedLive do
  use DemoWeb, :live_view
  alias Demo.{Catalog, Persistence.History}
  alias DemoWeb.Responses

  defmodule ReadError do
    defexception [:plug_status, message: "Page unavailable"]
  end

  @impl true
  def mount(%{"slug" => slug}, _session, socket) do
    unless is_binary(slug) and Regex.match?(~r/\A[a-zA-Z0-9_-]{1,80}\z/, slug) do
      raise ReadError, plug_status: 404
    end

    case History.published(slug) do
      {:ok, document, number} ->
        {:ok,
         assign(socket,
           page_title: "Published page",
           slug: slug,
           document: document,
           media_urls:
             Demo.Media.Durable.document_urls(document, %{actor: :reader, document_id: slug}),
           number: number,
           registry: Catalog.writing_registry(),
           receipt: nil
         )}

      {:error, :not_found} ->
        raise ReadError, plug_status: 404

      {:error, _} ->
        raise ReadError, plug_status: 503
    end
  end

  @impl true
  def handle_event("block_view_response", params, socket) do
    number = socket.assigns.number

    documents =
      case History.published(socket.assigns.slug) do
        {:ok, document, ^number} -> %{"published" => document}
        _ -> %{}
      end

    Responses.submit(socket, params, documents)
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  @impl true
  def render(assigns) do
    ~H"""
    <main class="workspace">
      <article class="sheet">
        <BlockView.render
          id="published"
          media_urls={@media_urls}
          document={@document}
          registry={@registry}
        />
        <Responses.receipt message={@receipt} />
      </article>
    </main>
    """
  end
end
