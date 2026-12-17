defmodule BlockView.Media.Target do
  @moduledoc "Server-held placement and source captured before an asynchronous media request."
  alias BlockView.{Document, Editor, Media, Slots}
  alias BlockView.Media.Source

  defstruct [:editor_id, :generation, :intent, :type, :parent, :index, :original]

  @type intent ::
          {:insert_after, String.t() | nil}
          | {:replace, String.t()}
          | {:append_gallery, String.t()}
  @type t :: %__MODULE__{}
  @spec capture(Editor.t(), term(), intent()) :: {:ok, t()} | {:error, Media.reason()}
  def capture(%{mode: :edit} = editor, generation, {:insert_after, nil} = intent) do
    {:ok,
     %__MODULE__{
       editor_id: editor.id,
       generation: generation,
       intent: intent,
       parent: :root,
       index: length(editor.document["blocks"])
     }}
  end

  def capture(%{mode: :edit} = editor, generation, {action, id} = intent) when is_binary(id) do
    with %{block: block, index: index, parent: parent} <- Document.locate(editor.document, id),
         true <- Map.has_key?(editor.registry, block["type"]),
         {:ok, original} <- snapshot(action, block["type"], block["attrs"]) do
      {:ok,
       %__MODULE__{
         editor_id: editor.id,
         generation: generation,
         intent: intent,
         type: block["type"],
         parent: parent,
         index: index,
         original: original
       }}
    else
      _ -> {:error, :invalid}
    end
  end

  def capture(_, _, _), do: {:error, :invalid}

  defp snapshot(:insert_after, _, _), do: {:ok, nil}

  defp snapshot(:replace, type, %{"url" => _} = attrs) do
    if Source.kind(type), do: {:ok, Map.take(attrs, ~w(url asset_id))}
  end

  defp snapshot(:append_gallery, "gallery", %{"items" => items})
       when is_list(items) and length(items) < 12, do: {:ok, items}

  defp snapshot(_, _, _), do: :error

  @spec commands(t(), Editor.t(), term(), Media.asset()) ::
          {:ok, [Editor.command()]} | {:error, Media.reason()}
  def commands(%__MODULE__{} = target, editor, generation, %{kind: kind, source: source})
      when kind in [:image, :audio, :video, :file] do
    if capture(editor, generation, target.intent) === {:ok, target} do
      with {:ok, attrs} <- Source.attrs(source) do
        command(target, editor, Atom.to_string(kind), attrs)
      end
    else
      {:error, :stale}
    end
  end

  def commands(_, _, _, _), do: {:error, :invalid}

  defp command(%{intent: {:insert_after, id}}, editor, type, attrs) do
    if type in Slots.insertion_types(%{editor | selected_id: id}) do
      {:ok, [{:insert, type, id, attrs}]}
    else
      {:error, :invalid}
    end
  end

  defp command(%{intent: {:replace, id}, type: type}, _, type, attrs) do
    {:ok, [{:update, id, Map.put_new(attrs, "asset_id", nil)}]}
  end

  defp command(%{intent: {:append_gallery, id}, original: items}, _, "image", attrs) do
    {:ok, [{:update, id, %{"items" => items ++ [Map.put(attrs, "alt", "")]}}]}
  end

  defp command(_, _, _, _), do: {:error, :invalid}
end
