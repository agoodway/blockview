defmodule BlockView.Editor.Selection do
  @moduledoc false
  alias BlockView.Editor.Traversal

  def single(editor, id, panel \\ nil) do
    %{
      editor
      | selected_id: id,
        selected_ids: List.wrap(id),
        anchor_id: id,
        panel: panel,
        query: ""
    }
  end

  def range(editor, id) do
    order = Traversal.ids(editor.document)
    anchor = editor.anchor_id || id
    first = Enum.find_index(order, &(&1 == anchor))
    last = Enum.find_index(order, &(&1 == id))

    if first && last do
      ids = Enum.slice(order, min(first, last)..max(first, last))
      {:ok, %{single(editor, id) | selected_ids: ids, anchor_id: anchor}}
    else
      {:error, :missing_block}
    end
  end

  def many(editor, [_ | _] = ids) do
    chosen = MapSet.new(ids)
    ordered = Enum.filter(Traversal.ids(editor.document), &MapSet.member?(chosen, &1))

    if length(ordered) == length(ids) do
      {:ok, %{single(editor, List.last(ids)) | selected_ids: ordered, anchor_id: hd(ids)}}
    else
      {:error, :invalid_selection}
    end
  end

  def many(_, _), do: {:error, :invalid_selection}

  def reconcile(editor) do
    selected = MapSet.new(editor.selected_ids)
    ids = Enum.filter(Traversal.ids(editor.document), &MapSet.member?(selected, &1))

    cond do
      editor.selected_id not in ids -> single(editor, List.last(ids))
      editor.anchor_id not in ids -> %{editor | selected_ids: ids, anchor_id: hd(ids)}
      true -> %{editor | selected_ids: ids}
    end
  end
end
