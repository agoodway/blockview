defmodule BlockView.Storage.Migrations do
  @moduledoc false

  def run(doc, version, version, _), do: {:ok, doc}
  def run(_, from, target, _) when from > target, do: {:error, :future_schema}

  def run(doc, from, target, steps) do
    case Map.fetch(steps, from) do
      :error ->
        {:error, {:missing_migration, from}}

      {:ok, step} ->
        with {:ok, next} <- migrate(doc, step) do
          run(next, from + 1, target, steps)
        else
          {:error, reason} -> {:error, {:migration, from, reason}}
        end
    end
  end

  defp migrate(doc, step) do
    with {:ok, doc} <- invoke(step[:document], doc) do
      case step[:blocks] do
        nil ->
          {:ok, doc}

        handlers ->
          with {:ok, blocks} <- walk(doc["blocks"], handlers) do
            {:ok, Map.put(doc, "blocks", blocks)}
          end
      end
    end
  end

  defp invoke(nil, value), do: {:ok, value}

  defp invoke(fun, value) do
    case fun.(value) do
      {:ok, result} when is_map(result) and not is_struct(result) -> {:ok, result}
      {:error, _} = error -> error
      _ -> {:error, :invalid_result}
    end
  rescue
    _ -> {:error, :callback_failed}
  end

  defp walk(blocks, handlers) when is_list(blocks) do
    walk_list(blocks, handlers, [])
  end

  defp walk(_, _), do: {:error, :invalid_blocks}

  defp walk_list([], _handlers, acc), do: {:ok, :lists.reverse(acc)}

  defp walk_list([block | rest], handlers, acc) do
    case migrate_block(block, handlers) do
      {:ok, next} -> walk_list(rest, handlers, [next | acc])
      error -> error
    end
  end

  defp migrate_block(%{"type" => type, "attrs" => attrs} = block, handlers)
       when is_binary(type) and is_map(attrs) do
    with {:ok, next} <- invoke(handlers[type], attrs) do
      updated = if next === attrs, do: block, else: %{block | "attrs" => next}
      migrate_slots(updated, handlers)
    end
  end

  defp migrate_block(_, _), do: {:error, :invalid_block}

  defp migrate_slots(%{"slots" => slots} = block, handlers)
       when is_map(slots) and not is_struct(slots) do
    case migrate_slots_iter(:maps.iterator(slots), slots, handlers) do
      {:ok, ^slots} -> {:ok, block}
      {:ok, updated_slots} -> {:ok, %{block | "slots" => updated_slots}}
      error -> error
    end
  end

  defp migrate_slots(%{"slots" => _}, _), do: {:error, :invalid_slots}
  defp migrate_slots(block, _), do: {:ok, block}

  defp migrate_slots_iter(iter, slots, handlers) do
    case :maps.next(iter) do
      :none ->
        {:ok, slots}

      {name, children, next_iter} ->
        case walk(children, handlers) do
          {:ok, next} ->
            next_slots = if next === children, do: slots, else: Map.put(slots, name, next)
            migrate_slots_iter(next_iter, next_slots, handlers)

          error ->
            error
        end
    end
  end
end
