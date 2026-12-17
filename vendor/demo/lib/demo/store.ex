defmodule Demo.Store do
  @moduledoc "Demo-only JSON storage. All documents disappear on restart."
  use Agent

  def start_link(_opts), do: Agent.start_link(fn -> %{} end, name: __MODULE__)
  def get(id), do: Agent.get(__MODULE__, &Map.get(&1, id))
  def put(id, bytes) when is_binary(bytes), do: Agent.update(__MODULE__, &Map.put(&1, id, bytes))

  def compare_and_put(id, expected, bytes) when is_binary(bytes) do
    Agent.get_and_update(__MODULE__, fn store ->
      if Map.get(store, id) == expected,
        do: {:ok, Map.put(store, id, bytes)},
        else: {:conflict, store}
    end)
  end
end
