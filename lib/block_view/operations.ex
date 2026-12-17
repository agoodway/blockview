defmodule BlockView.Operations do
  @moduledoc "Pure commands on a validated document. A nil insertion anchor appends."

  alias BlockView.{Document, Registry, Slots}

  @type command ::
          {:insert, String.t(), String.t() | nil}
          | {:update, String.t(), map()}
          | {:duplicate, String.t()}
          | {:delete, String.t()}
          | {:move, String.t(), :up | :down}
          | {:reorder, [String.t()]}
          | {:insert_into, String.t(), Document.destination()}
          | {:move_to, String.t(), Document.destination(), non_neg_integer() | :end}
          | {:reorder, Document.destination(), [String.t()]}

  @spec apply(Document.t(), command(), Registry.t()) :: {:ok, Document.t()} | {:error, term()}
  def apply(%{"version" => version, "blocks" => blocks} = document, command, registry)
      when version in [1, 2] and is_list(blocks), do: execute(document, command, registry)

  def apply(_, _, _), do: {:error, :invalid_document}

  @doc false
  def apply_with_id(%{"version" => version, "blocks" => blocks} = doc, {:insert, type, nil}, reg)
      when version in [1, 2] and is_list(blocks),
      do: insert_with_id(doc, type, :root, -1, reg)

  def apply_with_id(%{"version" => version, "blocks" => blocks} = doc, {:insert, type, id}, reg)
      when version in [1, 2] and is_list(blocks) do
    with {:ok, entry} <- lookup(doc, id) do
      insert_with_id(doc, type, entry.parent, entry.index + 1, reg)
    end
  end

  def apply_with_id(
        %{"version" => version, "blocks" => blocks} = doc,
        {:insert_into, type, target},
        reg
      )
      when version in [1, 2] and is_list(blocks),
      do: insert_with_id(doc, type, target, -1, reg)

  def apply_with_id(%{"version" => version, "blocks" => blocks} = doc, {:duplicate, id}, _)
      when version in [1, 2] and is_list(blocks) do
    with {:ok, entry} <- lookup(doc, id) do
      copy = Document.copy(entry.block)
      {:ok, update_in(doc, entry.path, &List.insert_at(&1, entry.index + 1, copy)), copy["id"]}
    end
  end

  def apply_with_id(_, _, _), do: {:error, :invalid_document}

  defp execute(doc, {:insert, type, nil}, registry), do: insert(doc, type, :root, -1, registry)

  defp execute(doc, {:insert, type, id}, registry) do
    with {:ok, entry} <- lookup(doc, id) do
      insert(doc, type, entry.parent, entry.index + 1, registry)
    end
  end

  defp execute(doc, {:insert_into, type, target}, registry),
    do: insert(doc, type, target, -1, registry)

  defp execute(doc, {:move_to, id, target, index}, registry) do
    with {:ok, entry} <- lookup(doc, id),
         :ok <- check_cycle(entry.block, target),
         rest = update_in(doc, entry.path, &List.delete_at(&1, entry.index)),
         {:ok, dest} <- destination(rest, target, registry),
         :ok <- check_placement(entry.block, dest, registry) do
      siblings = get_in(rest, dest.path)

      if index == :end or (is_integer(index) and index >= 0 and index <= length(siblings)) do
        at = if index == :end, do: -1, else: index
        {:ok, put_in(promote(rest, target), dest.path, List.insert_at(siblings, at, entry.block))}
      else
        {:error, :invalid_index}
      end
    end
  end

  defp execute(doc, {:reorder, ids}, registry), do: execute(doc, {:reorder, :root, ids}, registry)

  defp execute(doc, {:reorder, target, ids}, registry) when is_list(ids) do
    with {:ok, dest} <- destination(doc, target, registry) do
      siblings = get_in(doc, dest.path)

      cond do
        ids == [] and siblings == [] ->
          {:ok, doc}

        length(ids) == length(siblings) ->
          by_id = Map.new(siblings, &{&1["id"], &1})

          if map_size(:maps.from_keys(ids, true)) == map_size(by_id) do
            case reorder_siblings(ids, by_id, []) do
              {:ok, ordered} -> {:ok, put_in(doc, dest.path, ordered)}
              :error -> {:error, :invalid_order}
            end
          else
            {:error, :invalid_order}
          end

        true ->
          {:error, :invalid_order}
      end
    end
  end

  defp execute(%{"version" => 1, "blocks" => blocks} = doc, {:update, id, patch}, registry)
       when is_map(patch) do
    case update_v1(blocks, id, patch, registry, []) do
      {:ok, updated_blocks} -> {:ok, %{doc | "blocks" => updated_blocks}}
      error -> error
    end
  end

  defp execute(doc, {:update, id, patch}, registry) when is_map(patch) do
    with {:ok, entry} <- lookup(doc, id),
         block = entry.block,
         {:ok, module} <- Registry.fetch(registry, block["type"]),
         {:ok, attrs} <- Registry.validate(module, merge_attributes(module, block, patch)) do
      {:ok,
       update_in(doc, entry.path, fn siblings ->
         List.replace_at(siblings, entry.index, %{block | "attrs" => attrs})
       end)}
    else
      :error -> {:error, :unknown_type}
      error -> error
    end
  end

  defp execute(doc, {:duplicate, id}, _) do
    with {:ok, entry} <- lookup(doc, id) do
      copy = Document.copy(entry.block)
      {:ok, update_in(doc, entry.path, &List.insert_at(&1, entry.index + 1, copy))}
    end
  end

  defp execute(doc, {:delete, id}, _) do
    with {:ok, entry} <- lookup(doc, id) do
      {:ok, update_in(doc, entry.path, &List.delete_at(&1, entry.index))}
    end
  end

  defp execute(doc, {:move, id, direction}, _) when direction in [:up, :down] do
    with {:ok, entry} <- lookup(doc, id) do
      index = if direction == :up, do: max(entry.index - 1, 0), else: entry.index + 1

      {:ok,
       update_in(doc, entry.path, fn siblings ->
         siblings |> List.delete_at(entry.index) |> List.insert_at(index, entry.block)
       end)}
    end
  end

  defp execute(_, _, _), do: {:error, :invalid_command}

  defp reorder_siblings([], _by_id, acc), do: {:ok, :lists.reverse(acc)}

  defp reorder_siblings([id | rest], by_id, acc) do
    case by_id do
      %{^id => block} -> reorder_siblings(rest, by_id, [block | acc])
      _ -> :error
    end
  end

  defp update_v1([], _id, _patch, _registry, _acc), do: {:error, :missing_block}

  defp update_v1([%{"id" => id} = block | rest], id, patch, registry, acc) do
    with {:ok, module} <- Registry.fetch(registry, block["type"]),
         {:ok, attrs} <- Registry.validate(module, merge_attributes(module, block, patch)) do
      updated = %{block | "attrs" => attrs}
      {:ok, :lists.reverse(acc, [updated | rest])}
    else
      :error -> {:error, :unknown_type}
      error -> error
    end
  end

  defp update_v1([block | rest], id, patch, registry, acc) do
    update_v1(rest, id, patch, registry, [block | acc])
  end

  defp merge_attributes(module, block, %{"url" => _, "asset_id" => nil} = patch) do
    merged = Map.merge(block["attrs"], patch)

    if BlockView.Media.Source.kind(block["type"]) &&
         function_exported?(module, :optional_attributes, 0) &&
         "asset_id" in module.optional_attributes() do
      Map.delete(merged, "asset_id")
    else
      merged
    end
  end

  defp merge_attributes(_, block, patch), do: Map.merge(block["attrs"], patch)

  defp insert(doc, type, target, index, registry) do
    with {:ok, updated, _id} <- insert_with_id(doc, type, target, index, registry) do
      {:ok, updated}
    end
  end

  defp insert_with_id(doc, type, target, index, registry) do
    with {:ok, module} <- Registry.fetch(registry, type),
         {:ok, dest} <- destination(doc, target, registry),
         {:ok, attrs} <- Registry.validate(module, module.defaults()),
         id = Document.new_id(),
         block = %{"id" => id, "type" => type, "attrs" => attrs},
         :ok <- check_placement(block, dest, registry) do
      {doc, block} =
        if Slots.definitions(module) == %{} do
          {promote(doc, target), block}
        else
          {%{doc | "version" => 2}, Map.put(block, "slots", %{})}
        end

      {:ok, update_in(doc, dest.path, &List.insert_at(&1, index, block)), id}
    else
      :error -> {:error, :unknown_type}
      error -> error
    end
  end

  defp promote(doc, :root), do: doc
  defp promote(doc, _), do: %{doc | "version" => 2}

  defp lookup(doc, id) do
    case Document.locate(doc, id) do
      nil -> {:error, :missing_block}
      entry -> {:ok, entry}
    end
  end

  defp destination(_, :root, _), do: {:ok, %{path: ["blocks"], parent: nil, depth: 1, rule: :any}}

  defp destination(doc, {id, name}, registry) when is_binary(name) do
    with {:ok, entry} <- lookup(doc, id),
         type = entry.block["type"],
         {:ok, rule} <- Map.fetch(Slots.definitions(registry[type]), name) do
      {:ok,
       %{path: Document.child_path(entry, name), parent: type, depth: entry.depth + 1, rule: rule}}
    else
      :error -> {:error, :invalid_slot}
      error -> error
    end
  end

  defp destination(_, _, _), do: {:error, :invalid_slot}

  defp check_cycle(block, {id, _}) do
    if Document.find(%{"blocks" => [block]}, id), do: {:error, :cycle}, else: :ok
  end

  defp check_cycle(_, _), do: :ok

  defp check_placement(block, dest, registry) do
    type = block["type"]

    cond do
      not Slots.allowed?(registry[type], dest.parent, dest.rule, type) ->
        {:error, :forbidden_child}

      dest.depth + Document.height(block) - 1 > Document.max_depth() ->
        {:error, :max_depth}

      true ->
        :ok
    end
  end
end
