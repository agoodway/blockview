defmodule BlockView.Editor do
  @moduledoc """
  Pure editor state for a host LiveView. Authorize events before calling
  `handle/3`. Only the validated `document` belongs in persistent storage.
  """

  alias BlockView.{Document, Operations, Registry}
  alias BlockView.Editor.{History, Selection, Transaction, Traversal}

  @enforce_keys [:id, :document, :registry]
  defstruct [
    :id,
    :document,
    :registry,
    :selected_id,
    :panel,
    :saved_document,
    :anchor_id,
    :clipboard,
    selected_ids: [],
    revision: 0,
    history: %History{},
    mode: :view,
    query: "",
    errors: %{}
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          document: Document.t(),
          registry: Registry.t(),
          mode: :view | :edit,
          selected_id: String.t() | nil,
          selected_ids: [String.t()],
          anchor_id: String.t() | nil,
          saved_document: Document.t(),
          clipboard: Document.t() | nil,
          history: %History{},
          revision: non_neg_integer(),
          panel: :menu | :menu_before | :settings | nil,
          query: String.t(),
          errors: %{optional(String.t()) => String.t()}
        }

  @spec new(String.t(), Document.t(), Registry.t()) :: t()
  def new(id, document, registry) do
    %__MODULE__{id: id, document: document, saved_document: document, registry: registry}
  end

  @spec dirty?(t()) :: boolean()
  def dirty?(editor), do: editor.document !== editor.saved_document

  @doc "Set the clean baseline after a successful host save."
  @spec mark_saved(t()) :: t()
  def mark_saved(editor), do: History.break_group(%{editor | saved_document: editor.document})

  @type command ::
          Operations.command()
          | {:insert, String.t(), String.t() | nil, map()}
          | {:split, String.t(), String.t(), String.t()}
          | {:transform, String.t(), String.t(), map()}
          | {:remove_empty, String.t()}
          | {:paste, Document.t(), String.t() | nil}

  @doc "Apply commands as one undo step. Failure returns the original state with errors."
  @spec transact(t(), [command()]) :: t()
  def transact(%{mode: :edit} = editor, commands), do: commit(editor, commands, nil)
  def transact(editor, _), do: error(editor, "Switch to edit mode first.")

  @doc "Return the selected subtrees in document order as a clipboard document."
  @spec selection(t()) :: Document.t()
  def selection(editor) do
    %{editor.document | "blocks" => Traversal.roots(editor.document, editor.selected_ids)}
  end

  @spec handle(t(), term(), term()) :: t()
  def handle(editor, "block_view:deselect", %{"editor_id" => id, "id" => block_id}) do
    case editor do
      %__MODULE__{id: ^id, selected_id: ^block_id, panel: nil, errors: errors}
      when is_binary(block_id) and map_size(errors) == 0 ->
        editor |> Selection.single(nil) |> History.break_group()

      _ ->
        editor
    end
  end

  def handle(%__MODULE__{id: id} = editor, "block_view:" <> event, %{"editor_id" => id} = params) do
    next = dispatch(%{editor | errors: %{}}, event, params)
    next = if event != "update" and next.errors == %{}, do: History.break_group(next), else: next
    next = keep_field_errors(editor, next, event, params)

    if event == "update" && params["apply"] == "true" && next.panel == :settings &&
         next.selected_id == params["id"] && next.errors == %{},
       do: %{next | panel: nil},
       else: next
  end

  def handle(editor, _, _), do: editor

  defp keep_field_errors(%{revision: old}, %{revision: new} = next, _, _) when old != new,
    do: next

  defp keep_field_errors(
         %{selected_id: id, errors: errors},
         %{selected_id: id} = next,
         event,
         params
       )
       when not is_nil(id) and map_size(errors) > 0 do
    pending = Map.drop(errors, ["editor" | submitted_fields(id, event, params)])
    %{next | errors: Map.merge(pending, next.errors)}
  end

  defp keep_field_errors(_, next, _, _), do: next

  defp submitted_fields(id, "update", %{"id" => id, "attrs" => attrs}) when is_map(attrs),
    do: Map.keys(attrs)

  defp submitted_fields(_, _, _), do: []

  defp dispatch(%{mode: :view, document: %{"blocks" => []}} = editor, "toggle", %{
         "start" => choice
       })
       when choice in ["text", "menu"] do
    editing = dispatch(editor, "toggle", %{})

    case choice do
      "text" -> change(editing, {:insert, "text", nil})
      "menu" -> dispatch(editing, "menu", %{})
    end
  end

  defp dispatch(editor, "toggle", _) do
    mode = if editor.mode == :view, do: :edit, else: :view
    Selection.single(%{editor | mode: mode}, nil)
  end

  defp dispatch(%{mode: :view} = editor, _, _), do: error(editor, "Switch to edit mode first.")

  defp dispatch(editor, "menu", %{"id" => id, "before" => true}),
    do: select(editor, id, :menu_before)

  defp dispatch(editor, "menu", params) do
    case params["id"] do
      nil -> Selection.single(editor, nil, :menu)
      id -> select(editor, id, :menu)
    end
  end

  defp dispatch(editor, "undo", _), do: History.undo(editor)
  defp dispatch(editor, "redo", _), do: History.redo(editor)

  defp dispatch(editor, "select", %{"ids" => ids}),
    do: result(editor, Selection.many(editor, ids))

  defp dispatch(editor, "select", %{"id" => id} = params), do: activate(editor, id, params)

  defp dispatch(editor, "select_all", _),
    do: result(editor, Selection.many(editor, Traversal.ids(editor.document)))

  defp dispatch(editor, "navigate", %{"id" => id, "direction" => dir} = params)
       when dir in ["up", "down"] do
    case Traversal.adjacent(editor.document, id, if(dir == "up", do: :up, else: :down)) do
      {:ok, nil} -> editor
      {:ok, target} -> activate(editor, target, params)
      error -> result(editor, error)
    end
  end

  defp dispatch(editor, "split", %{"id" => id, "before" => left, "after" => right}),
    do: change(editor, {:split, id, left, right})

  defp dispatch(editor, "remove_empty", %{"id" => id}), do: change(editor, {:remove_empty, id})

  defp dispatch(editor, "transform", %{"id" => id, "type" => type, "attrs" => attrs}),
    do: change(editor, {:transform, id, type, attrs})

  defp dispatch(editor, action, %{"expected_json" => bytes} = params)
       when action in ["copy", "cut"],
       do: clipboard_event(editor, action, params, "expected", bytes)

  defp dispatch(editor, "paste", %{"data_json" => bytes} = params),
    do: clipboard_event(editor, "paste", params, "data", bytes)

  defp dispatch(editor, action, %{"id" => id} = params) when action in ["copy", "cut"] do
    case select(editor, id, nil) do
      %{errors: errors} = selected when errors == %{} ->
        dispatch(selected, action, Map.delete(params, "id"))

      failed ->
        failed
    end
  end

  defp dispatch(editor, action, params) when action in ["copy", "cut", "delete_selection"] do
    data = selection(editor)

    cond do
      data["blocks"] == [] ->
        error(editor, "Select blocks first.")

      Map.get(params, "expected", data) != data ->
        error(editor, "Selection changed.")

      action == "copy" ->
        %{editor | clipboard: data}

      true ->
        document = Traversal.delete_selected(editor.document, editor.selected_ids)
        cleared = Selection.single(%{editor | document: document}, nil)
        next = History.record(editor, cleared, nil)
        if action == "cut", do: %{next | clipboard: data}, else: next
    end
  end

  defp dispatch(editor, "paste", params) do
    data = Map.get(params, "data", editor.clipboard)

    anchor =
      Map.get_lazy(params, "after_id", fn ->
        List.last(selection(editor)["blocks"])["id"]
      end)

    change(editor, {:paste, data, anchor})
  end

  defp dispatch(editor, "settings", %{"id" => id}), do: select(editor, id, :settings)
  defp dispatch(editor, "close", _), do: %{editor | panel: nil, query: ""}

  defp dispatch(%{panel: panel} = editor, "search", %{"query" => query})
       when panel in [:menu, :menu_before] and is_binary(query),
       do: %{editor | query: query}

  defp dispatch(editor, "insert_into", %{"type" => type, "parent_id" => parent, "slot" => slot}),
    do: change(editor, {:insert_into, type, {parent, slot}})

  defp dispatch(editor, "move_to", %{"position" => position} = params) when is_binary(position) do
    values = Map.delete(params, "position")

    case Integer.parse(position) do
      _ when position == "" -> dispatch(editor, "move_to", values)
      {n, ""} when n > 0 -> dispatch(editor, "move_to", Map.put(values, "index", n - 1))
      _ -> error(editor, "Enter a positive position.")
    end
  end

  defp dispatch(editor, "move_to", %{"id" => id, "destination" => target} = params)
       when is_binary(target) do
    case String.split(target, ":", parts: 2) do
      ["root"] ->
        change(editor, {:move_to, id, :root, Map.get(params, "index", :end)})

      [parent, slot] ->
        change(editor, {:move_to, id, {parent, slot}, Map.get(params, "index", :end)})

      _ ->
        error(editor, "Invalid destination.")
    end
  end

  defp dispatch(editor, "insert", %{"type" => type, "before_id" => id}) when is_binary(id),
    do: transact(editor, [{:insert, type, id}, {:move, id, :down}])

  defp dispatch(editor, "insert", %{"type" => type, "attrs" => attrs} = params)
       when is_map(attrs),
       do: change(editor, {:insert, type, params["after_id"], attrs})

  defp dispatch(editor, "insert", %{"type" => type} = params),
    do: change(editor, {:insert, type, params["after_id"]})

  defp dispatch(editor, "update", %{"id" => id, "attrs" => attrs, "format" => true}),
    do: change(editor, {:update, id, attrs})

  defp dispatch(editor, "update", %{"id" => id, "attrs" => %{"content" => value} = attrs})
       when (is_binary(value) or is_list(value)) and map_size(attrs) == 1,
       do: commit(editor, [{:update, id, attrs}], id)

  defp dispatch(editor, "update", %{"id" => id, "attrs" => attrs}),
    do: change(editor, {:update, id, attrs})

  defp dispatch(editor, "duplicate", %{"id" => id}), do: change(editor, {:duplicate, id})
  defp dispatch(editor, "delete", %{"id" => id}), do: change(editor, {:delete, id})

  defp dispatch(editor, "move", %{"id" => id, "direction" => "up"}),
    do: change(editor, {:move, id, :up})

  defp dispatch(editor, "move", %{"id" => id, "direction" => "down"}),
    do: change(editor, {:move, id, :down})

  defp dispatch(editor, "reorder", %{"ids" => ids}), do: change(editor, {:reorder, ids})
  defp dispatch(editor, _, _), do: error(editor, "Invalid editor action.")

  defp clipboard_event(editor, action, params, key, bytes) do
    with true <- is_binary(bytes),
         {:ok, data} <- BlockView.Storage.decode_json(bytes) do
      params = params |> Map.delete(key <> "_json") |> Map.put(key, data)
      dispatch(editor, action, params)
    else
      _ -> result(editor, {:error, :invalid_clipboard})
    end
  end

  defp activate(editor, id, %{"extend" => true}), do: result(editor, Selection.range(editor, id))
  defp activate(editor, id, _), do: select(editor, id, nil)

  defp select(editor, id, panel) do
    if Traversal.find(editor.document, id),
      do: Selection.single(editor, id, panel),
      else: error(editor, "Block not found.")
  end

  defp change(editor, command), do: transact(editor, [command])

  defp commit(editor, commands, typing_id) do
    case Transaction.run(%{editor | errors: %{}}, commands) do
      {:ok, next} -> History.record(editor, next, typing_id)
      failure -> result(editor, failure)
    end
  end

  defp result(_, {:ok, next}), do: next
  defp result(editor, {:error, errors}) when is_map(errors), do: %{editor | errors: errors}
  defp result(editor, {:error, :unknown_type}), do: error(editor, "Unknown block type.")
  defp result(editor, {:error, :missing_block}), do: error(editor, "Block not found.")
  defp result(editor, {:error, :invalid_order}), do: error(editor, "Invalid block order.")
  defp result(editor, {:error, :invalid_clipboard}), do: error(editor, "Invalid clipboard data.")

  defp result(editor, {:error, :max_depth}),
    do: error(editor, "This would exceed the nesting limit.")

  defp result(editor, {:error, :cycle}), do: error(editor, "A block cannot contain itself.")

  defp result(editor, {:error, :forbidden_child}),
    do: error(editor, "This block is not allowed here.")

  defp result(editor, {:error, _}), do: error(editor, "Invalid block change.")

  defp error(editor, message), do: %{editor | errors: %{"editor" => message}}
end
