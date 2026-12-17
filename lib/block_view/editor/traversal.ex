defmodule BlockView.Editor.Traversal do
  @moduledoc false

  alias BlockView.Document

  def blocks(%{"version" => 1, "blocks" => blocks}), do: blocks
  def blocks(document), do: walk(document["blocks"], nil, []) |> :lists.reverse()

  def ids(%{"version" => 1, "blocks" => blocks}), do: collect_ids_flat(blocks, [])
  def ids(document), do: collect_ids_tree(document["blocks"], []) |> :lists.reverse()

  def find(document, id), do: Document.find(document, id)

  def roots(document, ids) do
    selected = MapSet.new(ids)
    walk(document["blocks"], selected, []) |> filter_selected_reverse(selected, [])
  end

  defp collect_ids_flat([], acc), do: :lists.reverse(acc)
  defp collect_ids_flat([%{"id" => id} | rest], acc), do: collect_ids_flat(rest, [id | acc])

  defp collect_ids_tree([], acc), do: acc

  defp collect_ids_tree([%{"id" => id, "slots" => slots} | rest], acc)
       when map_size(slots) > 0 do
    acc = collect_ids_slots(sorted_slots(slots), [id | acc])
    collect_ids_tree(rest, acc)
  end

  defp collect_ids_tree([%{"id" => id} | rest], acc), do: collect_ids_tree(rest, [id | acc])

  defp collect_ids_slots([], acc), do: acc

  defp collect_ids_slots([{_, list} | rest], acc) do
    collect_ids_slots(rest, collect_ids_tree(list, acc))
  end

  defp walk([], _stop, acc), do: acc

  defp walk([block | rest], stop, acc) do
    acc = [block | acc]

    acc =
      case block do
        %{"slots" => slots} when map_size(slots) > 0 ->
          if stop != nil and MapSet.member?(stop, block["id"]) do
            acc
          else
            walk_slots(sorted_slots(slots), stop, acc)
          end

        _ ->
          acc
      end

    walk(rest, stop, acc)
  end

  defp walk_slots([], _stop, acc), do: acc

  defp walk_slots([{_, list} | rest], stop, acc) do
    walk_slots(rest, stop, walk(list, stop, acc))
  end

  defp filter_selected_reverse([], _selected, acc), do: acc

  defp filter_selected_reverse([block | rest], selected, acc) do
    if MapSet.member?(selected, block["id"]) do
      filter_selected_reverse(rest, selected, [block | acc])
    else
      filter_selected_reverse(rest, selected, acc)
    end
  end

  def adjacent(%{"version" => 1, "blocks" => blocks}, id, :up) do
    adjacent_flat_up(blocks, id, nil)
  end

  def adjacent(%{"version" => 1, "blocks" => blocks}, id, :down) do
    adjacent_flat_down(blocks, id)
  end

  def adjacent(document, id, :up) do
    case adjacent_tree_up(document["blocks"], id, nil) do
      {:found, prev} -> {:ok, prev}
      {:cont, _} -> {:error, :missing_block}
    end
  end

  def adjacent(document, id, :down) do
    case adjacent_tree_down(document["blocks"], id, false) do
      {:found, next_id} -> {:ok, next_id}
      :after_target -> {:ok, nil}
      :not_found -> {:error, :missing_block}
    end
  end

  defp adjacent_flat_up([], _id, _prev), do: {:error, :missing_block}
  defp adjacent_flat_up([%{"id" => id} | _], id, prev), do: {:ok, prev}
  defp adjacent_flat_up([%{"id" => cur} | rest], id, _prev), do: adjacent_flat_up(rest, id, cur)

  defp adjacent_flat_down([], _id), do: {:error, :missing_block}
  defp adjacent_flat_down([%{"id" => id}], id), do: {:ok, nil}
  defp adjacent_flat_down([%{"id" => id}, %{"id" => next} | _], id), do: {:ok, next}
  defp adjacent_flat_down([_ | rest], id), do: adjacent_flat_down(rest, id)

  defp adjacent_tree_up([], _target, prev), do: {:cont, prev}
  defp adjacent_tree_up([%{"id" => target} | _], target, prev), do: {:found, prev}

  defp adjacent_tree_up([%{"id" => cur, "slots" => slots} | rest], target, _prev)
       when map_size(slots) > 0 do
    case adjacent_slots_up(sorted_slots(slots), target, cur) do
      {:found, _} = done -> done
      {:cont, prev} -> adjacent_tree_up(rest, target, prev)
    end
  end

  defp adjacent_tree_up([%{"id" => cur} | rest], target, _prev) do
    adjacent_tree_up(rest, target, cur)
  end

  defp adjacent_slots_up([], _target, prev), do: {:cont, prev}

  defp adjacent_slots_up([{_, list} | rest], target, prev) do
    case adjacent_tree_up(list, target, prev) do
      {:found, _} = done -> done
      {:cont, next_prev} -> adjacent_slots_up(rest, target, next_prev)
    end
  end

  defp adjacent_tree_down([], _target, true), do: :after_target
  defp adjacent_tree_down([], _target, false), do: :not_found
  defp adjacent_tree_down([%{"id" => next} | _], _target, true), do: {:found, next}

  defp adjacent_tree_down([%{"id" => target, "slots" => slots} | rest], target, false)
       when map_size(slots) > 0 do
    case adjacent_slots_down(sorted_slots(slots), target, true) do
      {:found, _} = done -> done
      :after_target -> adjacent_tree_down(rest, target, true)
    end
  end

  defp adjacent_tree_down([%{"id" => target} | rest], target, false) do
    adjacent_tree_down(rest, target, true)
  end

  defp adjacent_tree_down([%{"slots" => slots} | rest], target, false)
       when map_size(slots) > 0 do
    case adjacent_slots_down(sorted_slots(slots), target, false) do
      {:found, _} = done -> done
      :after_target -> adjacent_tree_down(rest, target, true)
      :not_found -> adjacent_tree_down(rest, target, false)
    end
  end

  defp adjacent_tree_down([_ | rest], target, false) do
    adjacent_tree_down(rest, target, false)
  end

  defp adjacent_slots_down([], _target, true), do: :after_target
  defp adjacent_slots_down([], _target, false), do: :not_found

  defp adjacent_slots_down([{_, list} | rest], target, seen?) do
    case adjacent_tree_down(list, target, seen?) do
      {:found, _} = done -> done
      :after_target -> adjacent_slots_down(rest, target, true)
      :not_found -> adjacent_slots_down(rest, target, false)
    end
  end

  defp sorted_slots(slots) when map_size(slots) == 1, do: :maps.to_list(slots)
  defp sorted_slots(slots), do: Enum.sort(slots)

  def rekey(blocks), do: Enum.map(blocks, &Document.copy/1)

  def splice(document, nil, additions),
    do: {:ok, Map.update!(document, "blocks", &(&1 ++ additions))}

  def splice(document, id, additions) do
    case replace_list(document["blocks"], id, additions, []) do
      {:ok, updated} -> {:ok, %{document | "blocks" => updated}}
      :not_found -> {:error, :missing_block}
    end
  end

  defp replace_list([], _id, _additions, _acc), do: :not_found

  defp replace_list([%{"id" => id} | rest], id, additions, acc) do
    {:ok, :lists.reverse(acc, additions ++ rest)}
  end

  defp replace_list([%{"slots" => slots} = block | rest], id, additions, acc)
       when map_size(slots) > 0 do
    case replace_slots(:maps.iterator(slots), slots, id, additions) do
      {:ok, updated_slots} ->
        {:ok, :lists.reverse(acc, [%{block | "slots" => updated_slots} | rest])}

      :not_found ->
        replace_list(rest, id, additions, [block | acc])
    end
  end

  defp replace_list([block | rest], id, additions, acc) do
    replace_list(rest, id, additions, [block | acc])
  end

  defp replace_slots(iter, slots, id, additions) do
    case :maps.next(iter) do
      :none ->
        :not_found

      {name, list, next_iter} ->
        case replace_list(list, id, additions, []) do
          {:ok, updated} -> {:ok, Map.put(slots, name, updated)}
          :not_found -> replace_slots(next_iter, slots, id, additions)
        end
    end
  end

  def delete_selected(document, ids) do
    selected = MapSet.new(ids)
    Map.update!(document, "blocks", &remove(&1, selected))
  end

  defp remove(blocks, selected) do
    for block <- blocks, not MapSet.member?(selected, block["id"]) do
      map_slots(block, &remove(&1, selected))
    end
  end

  defp map_slots(%{"slots" => slots} = block, fun) when map_size(slots) > 0 do
    %{block | "slots" => Map.new(slots, fn {name, list} -> {name, fun.(list)} end)}
  end

  defp map_slots(block, _), do: block
end
