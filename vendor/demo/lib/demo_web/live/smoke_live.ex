defmodule DemoWeb.SmokeLive do
  use DemoWeb, :live_view

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, count: 0, version: to_string(Application.spec(:block_view, :vsn)))}
  end

  @impl true
  def handle_event("ping", _, socket), do: {:noreply, update(socket, :count, &(&1 + 1))}

  @impl true
  def render(assigns) do
    ~H"""
    <main class="sheet">
      <h1 id="version">BlockView {@version}</h1>
      <button id="ping" phx-click="ping">Ping</button>
      <output id="count">{@count}</output>
    </main>
    """
  end
end
