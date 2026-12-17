defmodule BlockView.Editor.Transaction do
  @moduledoc false
  alias BlockView.{Codec, Document, Operations, Registry, Slots}
  alias BlockView.Editor.{Selection, Traversal}

  def run(editor, commands) when is_list(commands) do
    Enum.reduce_while(commands, {:ok, editor}, fn command, {:ok, current} ->
      case step(current, command) do
        {:ok, next} -> {:cont, {:ok, next}}
        {:error, _} = error -> {:halt, error}
      end
    end)
  end

  def run(_, _), do: {:error, :invalid_command}

  defp step(editor, {:insert, type, anchor, attrs}) when is_map(attrs) do
    with {:ok, inserted} <- step(editor, {:insert, type, anchor}) do
      step(inserted, {:update, inserted.selected_id, attrs})
    end
  end

  defp step(editor, {:split, id, left, right}) when is_binary(left) and is_binary(right) do
    with %{"type" => type, "attrs" => %{"content" => content}} when type in ["text", "heading"] <-
           Traversal.find(editor.document, id),
         {:ok, left, right} <- split(editor.registry[type], content, left, right),
         {:ok, inserted} <-
           run(editor, [{:update, id, %{"content" => left}}, {:insert, "text", id}]) do
      step(inserted, {:update, inserted.selected_id, %{"content" => right}})
    else
      {:error, _} = error -> error
      _ -> {:error, :invalid_split}
    end
  end

  defp step(editor, {:remove_empty, id}) do
    with %{"type" => type, "attrs" => %{"content" => ""}} when type in ["text", "heading"] <-
           Traversal.find(editor.document, id),
         {:ok, previous} <- Traversal.adjacent(editor.document, id, :up),
         {:ok, following} <- Traversal.adjacent(editor.document, id, :down),
         {:ok, deleted} <- step(editor, {:delete, id}) do
      {:ok, Selection.single(deleted, previous || following)}
    else
      _ -> {:error, :not_empty}
    end
  end

  defp step(editor, {:transform, id, type, patch}) when is_map(patch) do
    with %{block: %{"attrs" => attrs} = source} = entry <- Document.locate(editor.document, id),
         false <- Map.has_key?(source, "slots"),
         {:ok, module} <- Registry.fetch(editor.registry, type),
         {parent_type, rule} <- parent_rule(editor.document, entry.parent, editor.registry),
         true <- Slots.allowed?(module, parent_type, rule, type) or {:error, :forbidden_child},
         defaults = module.defaults(),
         carry = Map.take(attrs, Map.keys(defaults)),
         {:ok, normalized} <-
           Registry.validate(module, Map.merge(defaults, Map.merge(carry, patch))) do
      has_slots = Slots.definitions(module) != %{}

      target =
        if has_slots do
          %{"id" => id, "type" => type, "attrs" => normalized, "slots" => %{}}
        else
          %{"id" => id, "type" => type, "attrs" => normalized}
        end

      doc =
        editor.document
        |> update_in(entry.path, &List.replace_at(&1, entry.index, target))

      valid = if has_slots, do: %{doc | "version" => 2}, else: doc
      {:ok, Selection.single(%{editor | document: valid, revision: editor.revision + 1}, id)}
    else
      nil -> {:error, :missing_block}
      :error -> {:error, :unknown_type}
      true -> {:error, :container}
      error -> error
    end
  end

  defp step(editor, {:paste, data, after_id}) do
    with {:ok, %{"blocks" => [_ | _] = blocks}} <- Codec.load_fragment(data, editor.registry),
         {:ok, dest} <- paste_destination(editor.document, after_id, editor.registry),
         copies = Traversal.rekey(blocks),
         :ok <- check_paste_blocks(copies, dest, editor.registry) do
      promoted = promote(editor.document, copies)

      if promoted["version"] == 2 and not Slots.enabled?(editor.registry) do
        {:error, :invalid_clipboard}
      else
        valid =
          case dest.index do
            :end -> update_in(promoted, dest.path, &(&1 ++ copies))
            idx -> update_in(promoted, dest.path, &insert_slice_after(&1, idx, copies))
          end

        ids = Enum.map(copies, & &1["id"])

        {:ok,
         %{
           Selection.single(%{editor | document: valid}, List.last(ids))
           | selected_ids: ids,
             anchor_id: hd(ids)
         }}
      end
    else
      _ -> {:error, :invalid_clipboard}
    end
  end

  defp step(editor, {:insert, _, _} = command), do: apply_created(editor, command)
  defp step(editor, {:insert_into, _, _} = command), do: apply_created(editor, command)
  defp step(editor, {:duplicate, _} = command), do: apply_created(editor, command)

  defp step(editor, command) do
    with {:ok, document} <- Operations.apply(editor.document, command, editor.registry) do
      next = %{editor | document: document}

      case command do
        {:update, _, _} -> {:ok, next}
        _ -> {:ok, Selection.reconcile(next)}
      end
    end
  end

  defp apply_created(editor, command) do
    with {:ok, document, id} <-
           Operations.apply_with_id(editor.document, command, editor.registry) do
      {:ok, Selection.single(%{editor | document: document}, id)}
    end
  end

  defp parent_rule(_doc, :root, _registry), do: {nil, :any}

  defp parent_rule(doc, {parent_id, slot_name}, registry) do
    parent_type = Document.find(doc, parent_id)["type"]
    {parent_type, Slots.definitions(registry[parent_type])[slot_name]}
  end

  defp paste_destination(_doc, nil, _registry) do
    {:ok, %{path: ["blocks"], index: :end, parent_type: nil, rule: :any, depth: 1}}
  end

  defp paste_destination(doc, after_id, registry) do
    case Document.locate(doc, after_id) do
      nil ->
        {:error, :missing_block}

      entry ->
        {parent_type, rule} = parent_rule(doc, entry.parent, registry)

        {:ok,
         %{
           path: entry.path,
           index: entry.index,
           parent_type: parent_type,
           rule: rule,
           depth: entry.depth
         }}
    end
  end

  defp check_paste_blocks([], _dest, _registry), do: :ok

  defp check_paste_blocks([block | rest], dest, registry) do
    type = block["type"]
    module = registry[type]

    cond do
      not Slots.allowed?(module, dest.parent_type, dest.rule, type) ->
        {:error, :forbidden_child}

      dest.depth + Document.height(block) - 1 > Document.max_depth() ->
        {:error, :max_depth}

      true ->
        check_paste_blocks(rest, dest, registry)
    end
  end

  defp insert_slice_after(list, index, additions) do
    {before, after_list} = Enum.split(list, index + 1)
    before ++ additions ++ after_list
  end

  defp split(module, content, left, right)
       when module in [BlockView.Writing.Text, BlockView.Writing.Heading],
       do: BlockView.Writing.split_content(content, left, right)

  defp split(_, _, left, right), do: {:ok, left, right}

  defp promote(document, blocks) do
    if Enum.any?(blocks, &Map.has_key?(&1, "slots")),
      do: %{document | "version" => 2},
      else: document
  end
end
