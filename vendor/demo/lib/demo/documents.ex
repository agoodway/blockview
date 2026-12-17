defmodule Demo.Documents do
  alias BlockView.{Codec, Document}
  alias Demo.Store

  def load(id, registry, initial \\ &Document.empty/0) do
    bytes = Store.get(id)
    result = if bytes, do: Jason.decode(bytes), else: {:ok, initial.()}

    with {:ok, data} <- result,
         {:ok, document} <- Codec.load(data, registry) do
      {:ok, document, bytes}
    end
  end

  def save(id, editor, expected) when editor.errors == %{} do
    with {:ok, document} <- Codec.load(editor.document, editor.registry),
         {:ok, bytes} <- Jason.encode(document) do
      case Store.compare_and_put(id, expected, bytes) do
        :ok -> {:ok, bytes}
        :conflict -> {:error, :conflict}
      end
    end
  end

  def save(_id, _editor, _expected), do: {:error, :invalid_changes}

  def seed do
    %{
      "version" => 1,
      "blocks" => [
        %{"id" => "a", "type" => "text", "attrs" => %{"content" => "Hello"}}
      ]
    }
  end
end
