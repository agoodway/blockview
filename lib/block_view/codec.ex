defmodule BlockView.Codec do
  @moduledoc """
  Validates decoded v1 documents and, for registries with slots, v2 trees.
  Errors identify zero-based indices, nesting slot names around child errors.
  """

  alias BlockView.{Document, Registry, Slots}

  @doc "Validate and explicitly opt into v2 without changing IDs or adding slots."
  def migrate(document, registry) do
    with {:ok, valid} <- load(document, registry) do
      if Slots.enabled?(registry),
        do: {:ok, %{valid | "version" => 2}},
        else: {:error, :unsupported_version}
    end
  end

  @spec load(term(), Registry.t()) :: {:ok, Document.t()} | {:error, term()}
  def load(document, registry), do: validate(document, registry, nil)

  @doc false
  def load_fragment(document, registry), do: validate(document, registry, :defer_root_placement)

  defp validate(%{"version" => version, "blocks" => blocks} = document, registry, parent)
       when map_size(document) == 2 and is_list(blocks) and version in [1, 2] do
    if version == 1 or Slots.enabled?(registry) do
      context = %{registry: registry, version: version, depth: 1, parent: parent, rule: :any}

      with {:ok, valid, _} <- load_blocks(blocks, context, MapSet.new()) do
        {:ok, %{document | "blocks" => valid}}
      end
    else
      {:error, :unsupported_version}
    end
  end

  defp validate(%{"version" => version}, _, _) when version not in [1, 2],
    do: {:error, :unsupported_version}

  defp validate(_, _, _), do: {:error, :invalid_document}

  defp load_blocks(blocks, context, seen) do
    load_blocks_loop(blocks, 0, context, seen, [])
  end

  defp load_blocks_loop([], _index, _context, seen, acc) do
    {:ok, :lists.reverse(acc), seen}
  end

  defp load_blocks_loop([block | rest], index, context, seen, acc) do
    case load_block(block, context, seen) do
      {:ok, valid, seen} -> load_blocks_loop(rest, index + 1, context, seen, [valid | acc])
      {:error, reason} -> {:error, {index, reason}}
    end
  end

  defp load_block(%{"id" => id, "type" => type, "attrs" => attrs} = block, ctx, seen)
       when is_binary(id) and is_binary(type) and is_map(attrs) do
    with true <- ctx.depth <= Document.max_depth() or {:error, :max_depth},
         :ok <- validate_id(id, seen),
         {:ok, module} <- Registry.fetch(ctx.registry, type),
         true <-
           ctx.parent == :defer_root_placement or
             Slots.allowed?(module, ctx.parent, ctx.rule, type) or
             {:error, :forbidden_child},
         {:ok, normalized} <- Registry.validate(module, attrs) do
      valid = if normalized === attrs, do: block, else: %{block | "attrs" => normalized}
      seen = MapSet.put(seen, id)

      case valid do
        _ when map_size(valid) == 3 ->
          {:ok, valid, seen}

        %{"slots" => slots}
        when ctx.version == 2 and map_size(valid) == 4 and is_map(slots) and not is_struct(slots) ->
          load_slots(valid, slots, Slots.definitions(module), ctx, seen)

        _ ->
          {:error, :invalid_block}
      end
    else
      :error -> {:error, :unknown_type}
      error -> error
    end
  end

  defp load_block(_, _, _), do: {:error, :invalid_block}

  defp load_slots(_, _, definitions, _, _) when map_size(definitions) == 0,
    do: {:error, :invalid_slots}

  defp load_slots(block, slots, _definitions, _ctx, seen) when map_size(slots) == 0 do
    {:ok, block, seen}
  end

  defp load_slots(block, slots, definitions, ctx, seen) do
    entries = if map_size(slots) == 1, do: :maps.to_list(slots), else: Enum.sort(slots)
    load_slots_loop(entries, block, slots, definitions, ctx, seen)
  end

  defp load_slots_loop([], block, slots, _definitions, _ctx, seen) do
    valid = if slots === block["slots"], do: block, else: %{block | "slots" => slots}
    {:ok, valid, seen}
  end

  defp load_slots_loop([{name, children} | rest], block, slots, definitions, ctx, seen) do
    case definitions do
      %{^name => rule} when is_binary(name) and is_list(children) ->
        child = %{ctx | parent: block["type"], rule: rule, depth: ctx.depth + 1}

        case load_blocks(children, child, seen) do
          {:ok, valid, seen} ->
            next_slots = if valid === children, do: slots, else: Map.put(slots, name, valid)
            load_slots_loop(rest, block, next_slots, definitions, ctx, seen)

          {:error, reason} ->
            {:error, {name, reason}}
        end

      _ ->
        {:error, :invalid_slots}
    end
  end

  defp validate_id("", _seen), do: {:error, :invalid_id}

  defp validate_id(id, seen) do
    cond do
      not valid_id_bytes?(id) -> {:error, :invalid_id}
      MapSet.member?(seen, id) -> {:error, :duplicate_id}
      true -> :ok
    end
  end

  defp valid_id_bytes?(<<c, rest::binary>>)
       when c in ?a..?z or c in ?A..?Z or c in ?0..?9 or c == ?_ or c == ?- do
    valid_id_bytes?(rest)
  end

  defp valid_id_bytes?(<<>>), do: true
  defp valid_id_bytes?(_), do: false
end
