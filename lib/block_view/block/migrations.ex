defmodule BlockView.Block.Migrations do
  @moduledoc """
  Optional callbacks for versioned block attributes. Each migration key is
  the source version of a single step. Hosts pin a range per storage release
  with `handlers/2` and pass the result as the storage step's `:blocks`.
  """
  alias BlockView.Registry

  @type handler :: (map() -> {:ok, map()} | {:error, term()})
  @callback schema_version() :: pos_integer()
  @callback migrations() :: %{optional(pos_integer()) => handler()}

  @doc "Builds attribute handlers for explicit {source, target} transitions."
  @spec handlers(Registry.t(), %{optional(String.t()) => {pos_integer(), pos_integer()}}) ::
          {:ok, %{optional(String.t()) => handler()}} | {:error, {String.t(), term()}}
  def handlers(registry, transitions) do
    Enum.reduce_while(transitions, {:ok, %{}}, fn {type, range}, {:ok, acc} ->
      with {:ok, module} <- Registry.fetch(registry, type),
           {:ok, steps} <- steps(module, range) do
        {:cont, {:ok, Map.put(acc, type, &run(steps, &1))}}
      else
        :error -> {:halt, {:error, {type, :unknown_type}}}
        {:error, reason} -> {:halt, {:error, {type, reason}}}
      end
    end)
  end

  defp steps(module, {from, to})
       when is_integer(from) and from > 0 and is_integer(to) and to > from do
    with true <-
           Code.ensure_loaded?(module) and function_exported?(module, :schema_version, 0) and
             function_exported?(module, :migrations, 0),
         version when is_integer(version) and version >= to <- module.schema_version(),
         migrations when is_map(migrations) <- module.migrations() do
      sources = from..(to - 1)

      case Enum.find(sources, &(not is_function(migrations[&1], 1))) do
        nil -> {:ok, Enum.map(sources, &Map.fetch!(migrations, &1))}
        missing -> {:error, {:missing_migration, missing}}
      end
    else
      _ -> {:error, :invalid_schema}
    end
  rescue
    _ -> {:error, :callback_failed}
  end

  defp steps(_, _), do: {:error, :invalid_range}

  defp run(steps, attrs) do
    Enum.reduce_while(steps, {:ok, attrs}, fn step, {:ok, current} ->
      case step.(current) do
        {:ok, next} when is_map(next) and not is_struct(next) -> {:cont, {:ok, next}}
        {:error, _} = error -> {:halt, error}
        _ -> {:halt, {:error, :invalid_result}}
      end
    end)
  rescue
    _ -> {:error, :callback_failed}
  end
end
