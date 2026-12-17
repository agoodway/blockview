defmodule BlockView.Document do
  @moduledoc """
  JSON-compatible documents. Use BlockView.Codec.load/2 before traversal.
  Root blocks have depth one. A destination is :root or {parent_id, slot_name}.
  """
  @type block :: %{required(String.t()) => String.t() | map()}
  @type t :: %{required(String.t()) => 1 | 2 | [block()]}
  @type destination :: :root | {String.t(), String.t()}

  @spec empty() :: t()
  def empty, do: %{"version" => 1, "blocks" => []}
  @spec new_id() :: String.t()
  def new_id, do: :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)

  def max_depth, do: 8

  @doc "Preorder, with slots in lexical order and siblings in document order."
  def entries(document) do
    walk_entries(document["blocks"], :root, ["blocks"], 1, [])
    |> :lists.reverse()
  end

  defp walk_entries(blocks, parent, path, depth, acc) do
    walk_entries_list(blocks, 0, parent, path, depth, acc)
  end

  defp walk_entries_list([], _index, _parent, _path, _depth, acc), do: acc

  defp walk_entries_list([block | rest], index, parent, path, depth, acc) do
    entry = %{block: block, parent: parent, index: index, depth: depth, path: path}
    acc = [entry | acc]

    acc =
      case block do
        %{"slots" => slots} when map_size(slots) > 0 ->
          walk_entry_slots(sorted_slots(slots), block["id"], entry, depth + 1, acc)

        _ ->
          acc
      end

    walk_entries_list(rest, index + 1, parent, path, depth, acc)
  end

  defp walk_entry_slots([], _parent_id, _entry, _depth, acc), do: acc

  defp walk_entry_slots([{name, list} | rest], parent_id, entry, depth, acc) do
    acc = walk_entries(list, {parent_id, name}, child_path(entry, name), depth, acc)
    walk_entry_slots(rest, parent_id, entry, depth, acc)
  end

  def locate(_, nil), do: nil

  def locate(%{"version" => 1, "blocks" => blocks}, id) do
    locate_v1(blocks, id, 0)
  end

  def locate(document, id) do
    locate_tree(document["blocks"], id, :root, 1, [])
  end

  defp locate_v1([], _id, _index), do: nil

  defp locate_v1([%{"id" => id} = block | _], id, index) do
    %{block: block, index: index, parent: :root, path: ["blocks"], depth: 1}
  end

  defp locate_v1([_ | rest], id, index), do: locate_v1(rest, id, index + 1)

  defp locate_tree(blocks, target_id, parent, depth, rev_ancestors) do
    locate_list(blocks, 0, target_id, parent, depth, rev_ancestors)
  end

  defp locate_list([], _index, _target_id, _parent, _depth, _rev_ancestors), do: nil

  defp locate_list([%{"id" => target_id} = block | _], index, target_id, parent, depth, rev_anc) do
    %{
      block: block,
      parent: parent,
      index: index,
      depth: depth,
      path: build_path(rev_anc)
    }
  end

  defp locate_list([%{"slots" => slots} = block | rest], index, target_id, parent, depth, rev_anc)
       when map_size(slots) > 0 do
    case locate_slots(:maps.iterator(slots), target_id, block["id"], index, depth + 1, rev_anc) do
      nil -> locate_list(rest, index + 1, target_id, parent, depth, rev_anc)
      found -> found
    end
  end

  defp locate_list([_ | rest], index, target_id, parent, depth, rev_anc) do
    locate_list(rest, index + 1, target_id, parent, depth, rev_anc)
  end

  defp locate_slots(iter, target_id, parent_id, parent_index, depth, rev_anc) do
    case :maps.next(iter) do
      :none ->
        nil

      {name, list, next_iter} ->
        case locate_tree(list, target_id, {parent_id, name}, depth, [
               {parent_index, name} | rev_anc
             ]) do
          nil -> locate_slots(next_iter, target_id, parent_id, parent_index, depth, rev_anc)
          found -> found
        end
    end
  end

  defp build_path([]), do: ["blocks"]

  defp build_path(rev_ancestors) do
    ["blocks" | build_path_segments(:lists.reverse(rev_ancestors))]
  end

  defp build_path_segments([]), do: []

  defp build_path_segments([{index, name} | rest]) do
    [Access.at(index), Access.key("slots", %{}), Access.key(name, []) | build_path_segments(rest)]
  end

  @doc false
  def parent_slot(_, nil), do: nil
  def parent_slot(%{"version" => 1}, _), do: nil

  def parent_slot(%{"blocks" => blocks}, target_id) do
    find_parent_slot(blocks, target_id, nil)
  end

  defp find_parent_slot([], _target_id, _parent_info), do: nil
  defp find_parent_slot([%{"id" => target_id} | _], target_id, parent_info), do: parent_info

  defp find_parent_slot([%{"slots" => slots} = block | rest], target_id, parent_info)
       when map_size(slots) > 0 do
    case find_parent_in_slots(:maps.iterator(slots), target_id, block["type"]) do
      nil -> find_parent_slot(rest, target_id, parent_info)
      found -> found
    end
  end

  defp find_parent_slot([_ | rest], target_id, parent_info) do
    find_parent_slot(rest, target_id, parent_info)
  end

  defp find_parent_in_slots(iter, target_id, parent_type) do
    case :maps.next(iter) do
      :none ->
        nil

      {name, list, next_iter} ->
        case find_parent_slot(list, target_id, {parent_type, name}) do
          nil -> find_parent_in_slots(next_iter, target_id, parent_type)
          found -> found
        end
    end
  end

  def find(_, nil), do: nil

  def find(%{"version" => 1, "blocks" => blocks}, id), do: find_in_list(blocks, id)

  def find(%{"blocks" => blocks}, id), do: find_in_tree(blocks, id)

  defp find_in_list([], _id), do: nil
  defp find_in_list([%{"id" => id} = block | _], id), do: block
  defp find_in_list([_ | rest], id), do: find_in_list(rest, id)

  defp find_in_tree([], _id), do: nil
  defp find_in_tree([%{"id" => id} = block | _], id), do: block

  defp find_in_tree([%{"slots" => slots} | rest], id) when map_size(slots) > 0 do
    case find_in_slots(:maps.iterator(slots), id) do
      nil -> find_in_tree(rest, id)
      found -> found
    end
  end

  defp find_in_tree([_ | rest], id), do: find_in_tree(rest, id)

  defp find_in_slots(iter, id) do
    case :maps.next(iter) do
      :none ->
        nil

      {_name, list, next_iter} ->
        case find_in_tree(list, id) do
          nil -> find_in_slots(next_iter, id)
          found -> found
        end
    end
  end

  defp sorted_slots(slots) when map_size(slots) == 1 do
    :maps.to_list(slots)
  end

  defp sorted_slots(slots), do: Enum.sort(slots)

  @doc false
  def child_path(entry, name) do
    entry.path ++ [Access.at(entry.index), Access.key("slots", %{}), Access.key(name, [])]
  end

  def height(%{"slots" => slots}) when map_size(slots) > 0 do
    max_slot_height(:maps.iterator(slots), 0) + 1
  end

  def height(_block), do: 1

  defp max_slot_height(iter, best) do
    case :maps.next(iter) do
      :none ->
        best

      {_name, list, next_iter} ->
        max_slot_height(next_iter, max_list_height(list, best))
    end
  end

  defp max_list_height([], best), do: best

  defp max_list_height([block | rest], best) do
    h = height(block)
    max_list_height(rest, if(h > best, do: h, else: best))
  end

  @doc false
  def copy(block) do
    copy = Map.put(block, "id", new_id())

    if Map.has_key?(copy, "slots") do
      Map.update!(copy, "slots", fn slots ->
        Map.new(slots, fn {name, list} -> {name, Enum.map(list, &copy/1)} end)
      end)
    else
      copy
    end
  end
end
