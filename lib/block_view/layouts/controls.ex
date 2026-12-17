defmodule BlockView.Layouts.Controls do
  @moduledoc false
  use Phoenix.Component
  alias BlockView.{Document, Slots}

  def add(%{options_html: _options_html} = assigns) do
    ~H"""
    <form
      :if={@options_html}
      class="bv-placement"
      phx-submit="block_view:insert_into"
      phx-value-parent_id={@parent["id"]}
      phx-value-slot={@name}
    >
      <input type="hidden" name="editor_id" value={@editor.id} />
      <label>
        Add to {@name}
        <select name="type">
          {@options_html}
        </select>
      </label>
      <button type="submit">Add</button>
    </form>
    """
  end

  def add(assigns) do
    options =
      for type <- Slots.types(assigns.editor.registry, assigns.parent["type"], assigns.rule),
          do: {assigns.editor.registry[type].metadata().label, type}

    assigns = assign(assigns, :options, Enum.sort(options))

    ~H"""
    <form
      :if={@options != []}
      class="bv-placement"
      phx-submit="block_view:insert_into"
      phx-value-parent_id={@parent["id"]}
      phx-value-slot={@name}
    >
      <input type="hidden" name="editor_id" value={@editor.id} />
      <label>
        Add to {@name}
        <select name="type">
          <option :for={{label, type} <- @options} value={type}>{label}</option>
        </select>
      </label>
      <button type="submit">Add</button>
    </form>
    """
  end

  def move(assigns) do
    indexed = Map.get(assigns, :indexed, false)

    assigns =
      assign(assigns,
        indexed: indexed,
        options: destinations(assigns.editor, assigns.block, indexed)
      )

    ~H"""
    <form
      :if={@options != [] && @indexed}
      class="bv-placement bv-placement-dialog"
      phx-submit="block_view:move_to"
      phx-value-id={@block["id"]}
    >
      <input type="hidden" name="editor_id" value={@editor.id} />
      <label>
        Destination
        <select name="destination">
          <option :for={{label, value} <- @options} value={value}>{label}</option>
        </select>
      </label>
      <label>
        Position
        <input
          name="position"
          type="number"
          min="1"
          step="1"
          inputmode="numeric"
          placeholder="Last"
          aria-describedby={"bv-move-hint-#{@editor.id}-#{@block["id"]}"}
        />
        <small id={"bv-move-hint-#{@editor.id}-#{@block["id"]}"}>Leave empty to place it at the end.</small>
      </label>
      <footer>
        <button type="button" data-dismiss>Cancel</button>
        <button type="submit">Move</button>
      </footer>
    </form>
    <form
      :if={@options != [] && !@indexed}
      class="bv-placement"
      phx-submit="block_view:move_to"
      phx-value-id={@block["id"]}
    >
      <input type="hidden" name="editor_id" value={@editor.id} />
      <label>
        Move to end of
        <select name="destination">
          <option :for={{label, value} <- @options} value={value}>{label}</option>
        </select>
      </label>
      <button type="submit">Move</button>
    </form>
    """
  end

  def breadcrumbs(assigns) do
    editor = assigns.editor
    path = find_ancestors(editor.document["blocks"], editor.selected_id, [])
    assigns = assign(assigns, :path, path)

    ~H"""
    <nav :if={@path != []} aria-label="Block path" class="bv-path">
      <button
        :for={entry <- @path}
        type="button"
        phx-click="block_view:select"
        phx-value-editor_id={@editor.id}
        phx-value-id={entry.block["id"]}
        aria-current={if entry.block["id"] == @editor.selected_id, do: "true"}
      >
        {@editor.registry[entry.block["type"]].metadata().label}{if entry.block["type"] == "column",
          do: " #{entry.index + 1}"}
      </button>
    </nav>
    """
  end

  defp find_ancestors(_blocks, nil, _acc), do: []

  defp find_ancestors(blocks, target_id, acc) do
    find_ancestors_list(blocks, 0, target_id, acc)
  end

  defp find_ancestors_list([], _index, _target_id, _acc), do: []

  defp find_ancestors_list([%{"id" => target_id} = block | _], index, target_id, acc) do
    :lists.reverse([%{block: block, index: index} | acc])
  end

  defp find_ancestors_list([%{"slots" => slots} = block | rest], index, target_id, acc)
       when map_size(slots) > 0 do
    case find_ancestors_slots(:maps.iterator(slots), target_id, [
           %{block: block, index: index} | acc
         ]) do
      [] -> find_ancestors_list(rest, index + 1, target_id, acc)
      found -> found
    end
  end

  defp find_ancestors_list([_ | rest], index, target_id, acc) do
    find_ancestors_list(rest, index + 1, target_id, acc)
  end

  defp find_ancestors_slots(iter, target_id, acc) do
    case :maps.next(iter) do
      :none ->
        []

      {_name, list, next_iter} ->
        case find_ancestors_list(list, 0, target_id, acc) do
          [] -> find_ancestors_slots(next_iter, target_id, acc)
          found -> found
        end
    end
  end

  def destinations(editor, block, include_current \\ false) do
    type = block["type"]
    mod = editor.registry[type]
    block_id = block["id"]
    current = Document.locate(editor.document, block_id).parent
    height = Document.height(block)
    max_parent_depth = Document.max_depth() - height

    slot_defs =
      for {t, m} <- editor.registry,
          defs = Slots.definitions(m),
          map_size(defs) > 0,
          into: %{} do
        sorted = if map_size(defs) == 1, do: :maps.to_list(defs), else: Enum.sort(defs)

        allowed =
          for {name, rule} <- sorted,
              Slots.allowed?(mod, t, rule, type),
              do: name

        {t, {m.metadata().label, sorted, allowed}}
      end

    root =
      if (include_current or current != :root) and Slots.allowed?(mod, nil, :any, type),
        do: [{"Page", "root"}],
        else: []

    nested =
      collect_destinations(
        editor.document["blocks"],
        "",
        1,
        max_parent_depth,
        block_id,
        current,
        include_current,
        slot_defs,
        []
      )
      |> :lists.reverse()

    root ++ nested
  end

  defp collect_destinations(
         blocks,
         prefix,
         depth,
         max_parent_depth,
         excluded_id,
         current,
         include_current,
         slot_defs,
         acc
       ) do
    collect_dest_list(
      blocks,
      0,
      prefix,
      depth,
      max_parent_depth,
      excluded_id,
      current,
      include_current,
      slot_defs,
      acc
    )
  end

  defp collect_dest_list([], _, _, _, _, _, _, _, _, acc), do: acc

  defp collect_dest_list(
         [%{"id" => excluded_id} | rest],
         index,
         prefix,
         depth,
         max_parent_depth,
         excluded_id,
         current,
         include_current,
         slot_defs,
         acc
       ) do
    collect_dest_list(
      rest,
      index + 1,
      prefix,
      depth,
      max_parent_depth,
      excluded_id,
      current,
      include_current,
      slot_defs,
      acc
    )
  end

  defp collect_dest_list(
         [%{"type" => parent_type} = parent | rest],
         index,
         prefix,
         depth,
         max_parent_depth,
         excluded_id,
         current,
         include_current,
         slot_defs,
         acc
       ) do
    acc =
      case slot_defs do
        %{^parent_type => {label, sorted_slots, allowed_slots}} ->
          id = parent["id"]
          path_label = "#{prefix}#{label} #{index + 1}"

          acc =
            if depth <= max_parent_depth do
              add_allowed_slots(allowed_slots, id, path_label, current, include_current, acc)
            else
              acc
            end

          case parent do
            %{"slots" => slots} when map_size(slots) > 0 and depth < max_parent_depth ->
              collect_dest_slots(
                sorted_slots,
                slots,
                path_label,
                depth + 1,
                max_parent_depth,
                excluded_id,
                current,
                include_current,
                slot_defs,
                acc
              )

            _ ->
              acc
          end

        _ ->
          acc
      end

    collect_dest_list(
      rest,
      index + 1,
      prefix,
      depth,
      max_parent_depth,
      excluded_id,
      current,
      include_current,
      slot_defs,
      acc
    )
  end

  defp add_allowed_slots([], _id, _path_label, _current, _include_current, acc), do: acc

  defp add_allowed_slots([name | rest], id, path_label, current, include_current, acc) do
    acc =
      if include_current or {id, name} != current do
        [{"#{path_label} / #{name}", "#{id}:#{name}"} | acc]
      else
        acc
      end

    add_allowed_slots(rest, id, path_label, current, include_current, acc)
  end

  defp collect_dest_slots([], _, _, _, _, _, _, _, _, acc), do: acc

  defp collect_dest_slots(
         [{name, _rule} | rest],
         slots,
         path_label,
         depth,
         max_parent_depth,
         excluded_id,
         current,
         include_current,
         slot_defs,
         acc
       ) do
    acc =
      case slots do
        %{^name => [_ | _] = children} ->
          collect_destinations(
            children,
            "#{path_label} / #{name} / ",
            depth,
            max_parent_depth,
            excluded_id,
            current,
            include_current,
            slot_defs,
            acc
          )

        _ ->
          acc
      end

    collect_dest_slots(
      rest,
      slots,
      path_label,
      depth,
      max_parent_depth,
      excluded_id,
      current,
      include_current,
      slot_defs,
      acc
    )
  end
end
