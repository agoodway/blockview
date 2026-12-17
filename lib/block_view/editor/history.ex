defmodule BlockView.Editor.History do
  @moduledoc false

  @limit 100
  @interval 750
  @snapshot [:document, :selected_id, :selected_ids, :anchor_id]
  defstruct past: [], future: [], typing: nil

  def break_group(editor), do: put_in(editor.history.typing, nil)

  def record(previous, next, typing_id) do
    history = previous.history
    now = System.monotonic_time(:millisecond)

    cond do
      next.document === previous.document ->
        if typing_id, do: next, else: break_group(next)

      typing_id && continuing?(history.typing, typing_id, now) ->
        put_in(next.history.typing, {typing_id, now})

      true ->
        past = [Map.take(previous, @snapshot) | Enum.take(history.past, @limit - 1)]
        %{next | history: %__MODULE__{past: past, typing: typing_id && {typing_id, now}}}
    end
  end

  defp continuing?({id, time}, id, now), do: now - time <= @interval
  defp continuing?(_, _, _), do: false

  def undo(editor), do: restore(editor, :past, :future)
  def redo(editor), do: restore(editor, :future, :past)

  defp restore(editor, from, to) do
    case Map.fetch!(editor.history, from) do
      [] ->
        break_group(editor)

      [snapshot | rest] ->
        stack = [Map.take(editor, @snapshot) | Map.fetch!(editor.history, to)]
        history = %__MODULE__{} |> Map.put(from, rest) |> Map.put(to, stack)

        editor
        |> Map.merge(snapshot)
        |> Map.merge(%{
          history: history,
          panel: nil,
          query: "",
          errors: %{},
          revision: editor.revision + 1
        })
    end
  end
end
