defmodule BlockView.CodecTest do
  use ExUnit.Case, async: true
  alias BlockView.{Codec, Document, Registry}
  alias BlockView.Test.SampleBlock

  setup do
    {:ok, registry} = Registry.new(%{"text" => SampleBlock})
    document = Jason.decode!(File.read!("test/fixtures/document_v1.json"))
    %{registry: registry, document: document, block: hd(document["blocks"])}
  end

  test "round trips the wire fixture and accepts empty documents", %{
    document: document,
    registry: registry
  } do
    assert {:ok, ^document} = Codec.load(document, registry)
    decoded = document |> Jason.encode!() |> Jason.decode!()
    assert {:ok, ^document} = Codec.load(decoded, registry)
    assert Codec.load(Document.empty(), registry) == {:ok, Document.empty()}
  end

  test "requires exactly the v1 envelope", %{document: document, registry: registry} do
    for invalid <- [
          nil,
          [],
          %{},
          %{version: 1, blocks: []},
          Map.delete(document, "version"),
          Map.delete(document, "blocks"),
          Map.put(document, "version", 2),
          Map.put(document, "version", 1.0),
          Map.put(document, "blocks", %{}),
          Map.put(document, "selected_id", "a")
        ] do
      assert {:error, reason} = Codec.load(invalid, registry)
      refute match?({_, _}, reason)
    end
  end

  test "requires unique DOM-safe ids", %{block: block, document: document, registry: registry} do
    assert {:error, {1, _}} = Codec.load(%{document | "blocks" => [block, block]}, registry)

    for id <- [nil, 1, "", "a b", "a.b", "a\n", "é", "<script>"] do
      assert {:error, {0, _}} =
               Codec.load(put_in(document, ["blocks"], [%{block | "id" => id}]), registry)
    end

    valid = %{document | "blocks" => [%{block | "id" => "Z_a-0"}]}
    assert {:ok, ^valid} = Codec.load(valid, registry)
  end

  test "errors identify the offending block without returning a valid prefix", %{
    block: first,
    document: document,
    registry: registry
  } do
    second = %{first | "id" => "b"}

    for invalid <- [
          nil,
          [],
          Map.delete(second, "id"),
          Map.delete(second, "attrs"),
          Map.delete(second, "type"),
          Map.put(second, "module", "System"),
          Map.put(second, "function", "render"),
          %{second | "type" => "System"},
          %{second | "type" => :text},
          %{second | "attrs" => []},
          %{second | "attrs" => %{}},
          put_in(second, ["attrs", "content"], 123),
          put_in(second, ["attrs", "extra"], "value")
        ] do
      assert {:error, {1, _}} = Codec.load(%{document | "blocks" => [first, invalid]}, registry)
    end
  end

  defmodule Normalizing do
    defdelegate metadata(), to: SampleBlock
    defdelegate defaults(), to: SampleBlock
    defdelegate render(assigns), to: SampleBlock
    def validate(attrs), do: {:ok, Map.update!(attrs, "content", &String.upcase/1)}
  end

  test "retains validator output and document order", %{block: first, document: document} do
    {:ok, registry} = Registry.new(%{"text" => SampleBlock, "caps" => Normalizing})
    second = %{first | "id" => "b", "type" => "caps"}

    assert {:ok, %{"blocks" => [^first, normalized]}} =
             Codec.load(%{document | "blocks" => [first, second]}, registry)

    assert normalized == put_in(second, ["attrs", "content"], "HELLO")
  end
end
