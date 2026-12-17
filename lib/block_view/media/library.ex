defmodule BlockView.Media.Library do
  @moduledoc false
  use Phoenix.LiveComponent
  alias BlockView.Media.{Picker, Source}

  @impl true
  def update(assigns, socket) do
    previous = socket.assigns[:request_id]
    socket = assign(socket, assigns)

    if previous == assigns.request_id do
      {:ok, socket}
    else
      {:ok, page(socket, "", nil, [])}
    end
  end

  @impl true
  def handle_event("search", %{"query" => query}, socket) when is_binary(query) do
    {:noreply, page(socket, query, nil, [])}
  end

  def handle_event("next", _, %{assigns: %{next: next} = a} = socket) when not is_nil(next) do
    {:noreply, page(socket, a.query, next, [a.cursor | a.history])}
  end

  def handle_event("previous", _, %{assigns: %{history: [cursor | history]} = a} = socket) do
    {:noreply, page(socket, a.query, cursor, history)}
  end

  def handle_event("choose", %{"id" => id}, %{assigns: a} = socket) do
    with %{source: {:asset, ^id}} = item <- Enum.find(a.items, &(&1.source == {:asset, id})),
         :ok <- a.media.adapter.authorize(a.media.context, :list, nil) do
      asset = Map.take(item, [:kind, :source])
      send_update(Picker, id: a.picker_id, selection: {a.request_id, asset})
      {:noreply, socket}
    else
      _ -> {:noreply, assign(socket, error: true, items: [])}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp page(socket, query, cursor, history) do
    %{adapter: adapter, context: context} = socket.assigns.media
    socket = assign(socket, query: query, cursor: cursor, history: history)

    with :ok <- adapter.authorize(context, :list, nil),
         {:ok, items, next} <- adapter.list(query, cursor, context) do
      assign(socket, items: items, next: next, error: false)
    else
      {:error, _} -> assign(socket, items: [], next: nil, error: true)
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id} data-bv-media-library>
      <form id={@id <> "-search"} phx-change="search" phx-submit="search" phx-target={@myself}>
        <label for={@id <> "-query"}>Search media</label>
        <input type="search" id={@id <> "-query"} name="query" value={@query} phx-debounce="200" />
      </form>
      <p :if={@error} role="alert">Media library unavailable. Please try again.</p>
      <p :if={!@error && @items == []} role="status">No media found.</p>
      <ul>
        <li :for={%{source: {:asset, id}} = item <- @items} :key={id}>
          <button type="button" phx-click="choose" phx-target={@myself} phx-value-id={id}>
            <img
              :if={Source.valid_display_url?(item[:thumbnail_url])}
              src={item.thumbnail_url}
              alt=""
              loading="lazy"
            />
            {item.label}
          </button>
        </li>
      </ul>
      <button :if={@history != []} type="button" phx-click="previous" phx-target={@myself}>Previous page</button>
      <button :if={!is_nil(@next)} type="button" phx-click="next" phx-target={@myself}>Next page</button>
    </div>
    """
  end
end
