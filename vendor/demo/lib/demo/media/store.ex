defmodule Demo.Media.Store do
  @moduledoc """
  Temporary bearer URLs for the local playground. Each object belongs to
  the calling LiveView. Keep deleted blocks recoverable until reset or exit.
  """
  use GenServer

  def start_link(_), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)
  def put(token, asset), do: GenServer.call(__MODULE__, {:put, token, asset})
  def fetch(token), do: GenServer.call(__MODULE__, {:fetch, token})
  def clear(), do: GenServer.call(__MODULE__, :clear)

  @impl true
  def init(state), do: {:ok, state}

  @impl true
  def handle_call({:put, token, asset}, {owner, _}, files) do
    used = Enum.sum_by(files, fn {_, file} -> byte_size(file.asset.bytes) end)

    if map_size(files) < 128 and used + byte_size(asset.bytes) <= 64 * 1024 * 1024 and
         not Map.has_key?(files, token) do
      file = %{owner: owner, monitor: Process.monitor(owner), asset: asset}
      {:reply, :ok, Map.put(files, token, file)}
    else
      {:reply,
       {:error,
        "Upload storage is full. Space is shared across tabs. Try again after uploads are released."},
       files}
    end
  end

  def handle_call({:fetch, token}, _, files) do
    case Map.fetch(files, token) do
      {:ok, file} -> {:reply, {:ok, file.asset}, files}
      :error -> {:reply, :error, files}
    end
  end

  def handle_call(:clear, {owner, _}, files) do
    {removed, kept} = Map.split_with(files, fn {_, file} -> file.owner == owner end)
    for {_, file} <- removed, do: Process.demonitor(file.monitor, [:flush])
    {:reply, :ok, kept}
  end

  @impl true
  def handle_info({:DOWN, ref, :process, _, _}, files) do
    {:noreply, Map.reject(files, fn {_, file} -> file.monitor == ref end)}
  end
end
