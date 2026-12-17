defmodule BlockView.WritingTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Editor, Registry, Writing}

  setup do
    {:ok, registry} = Registry.new(Map.merge(BlockView.builtins(), Writing.blocks()))
    %{registry: registry}
  end

  defp document(registry, type, content) do
    attrs = Map.put(registry[type].defaults(), "content", content)
    %{"version" => 1, "blocks" => [%{"id" => "a", "type" => type, "attrs" => attrs}]}
  end

  test "plain v1 payloads stay plain and formatted content round trips only when enabled", %{
    registry: registry
  } do
    for type <- ~w(heading text) do
      plain = document(registry, type, "<a>\n🌿")
      assert {:ok, ^plain} = Codec.load(plain, registry)
      assert {:ok, ^plain} = Codec.load(plain, BlockView.builtins())

      runs = [
        %{"marks" => ["strong", "em"], "text" => "<script>"},
        %{"marks" => [], "text" => "&"}
      ]

      rich = document(registry, type, runs)
      assert {:ok, ^rich} = Codec.load(JSON.decode!(JSON.encode!(rich)), registry)
      assert {:error, _} = Codec.load(rich, BlockView.builtins())
      html = render_component(&BlockView.render/1, id: "out", document: rich, registry: registry)
      assert html =~ "><strong><em>&lt;script&gt;</em></strong>&amp;</"
      refute html =~ "<script>"
      refute html =~ "phx-hook"
    end
  end

  test "paragraph alignment and scripts survive storage and rendering", %{registry: registry} do
    runs = [%{"text" => "2", "marks" => ["sup"]}, %{"text" => "n", "marks" => ["sub"]}]
    doc = document(registry, "text", runs)
    aligned = put_in(doc, ["blocks", Access.at(0), "attrs", "alignment"], "justify")
    assert {:ok, ^aligned} = Codec.load(aligned, registry)
    html = render_component(&BlockView.render/1, id: "out", document: aligned, registry: registry)
    assert html =~ ~s(data-alignment="justify")
    assert html =~ "<sup>2</sup><sub>n</sub>"

    assert {:error, _} =
             Codec.load(
               put_in(aligned, ["blocks", Access.at(0), "attrs", "alignment"], "invalid"),
               registry
             )

    assert {:error, _} =
             Codec.load(
               document(registry, "text", [%{"text" => "x", "marks" => ["sub", "sup"]}]),
               registry
             )
  end

  test "inline links and colors render escaped values from a validated document", %{
    registry: registry
  } do
    marks = ["u", "link:https://example.org/path?a=1&b=2", "color:pine", "highlight:cobalt"]
    rich = document(registry, "text", [%{"text" => "<Kalsoy>", "marks" => marks}])
    assert {:ok, ^rich} = Codec.load(rich, registry)
    html = render_component(&BlockView.render/1, id: "out", document: rich, registry: registry)
    assert html =~ ~s(<u><a href="https://example.org/path?a=1&amp;b=2">)

    assert html =~
             ~s(<span data-bv-color="pine"><span data-bv-highlight="cobalt">&lt;Kalsoy&gt;</span></span>)
  end

  test "rejects unsafe links, arbitrary colors and duplicate mark properties", %{
    registry: registry
  } do
    for marks <- [
          ["link:javascript:alert(1)"],
          ["link:https://example.org/Köln"],
          ["link:https://example.org/a|b"],
          ["link:http://example.org"],
          ["link:https://"],
          ["link:https://user@example.org"],
          ["link:https://example.org", "link:https://example.com"],
          ["color:pine", "color:brick"],
          ["highlight:#fff"],
          ["color:expression()"],
          [123]
        ] do
      assert {:error, _} =
               Codec.load(
                 document(registry, "text", [%{"text" => "x", "marks" => marks}]),
                 registry
               )
    end
  end

  test "native controls remain available before enhancement", %{registry: registry} do
    for {type, tag} <- [{"heading", "input"}, {"text", "textarea"}] do
      runs = [%{"marks" => ["code"], "text" => "</textarea><img>"}]
      editor = Editor.new("writer", document(registry, type, runs), registry)
      editor = %{editor | mode: :edit, selected_id: "a"}
      html = render_component(&Writing.editor/1, editor: editor)
      assert html =~ ~s(phx-hook="BlockViewWriting")
      assert html =~ ~s(<#{tag} id="writer-content-a")
      assert html =~ ~s(name="attrs[content]")
      assert html =~ "&lt;/textarea&gt;&lt;img&gt;"
      refute html =~ "<img>"
    end
  end

  test "rejects malformed marks, markup attributes, invalid UTF-8 and excessive text", %{
    registry: registry
  } do
    for type <- ~w(text heading),
        bad <- [
          [],
          [false],
          [%{"text" => "x"}],
          [%{"text" => "", "marks" => []}],
          [%{"text" => "x", "marks" => ["script"]}],
          [%{"text" => "x", "marks" => ["s", "s"]}],
          [%{"text" => "x", "marks" => ["em"], "onclick" => "alert()"}],
          [%{"text" => <<255>>, "marks" => []}]
        ] do
      assert {:error, _} = Codec.load(document(registry, type, bad), registry)
    end

    long = [%{"marks" => ["s"], "text" => String.duplicate("a", 10_001)}]
    assert {:error, _} = Codec.load(document(registry, "text", long), registry)
  end

  test "splitting marked text handles multibyte boundaries and selected gaps" do
    a = %{"marks" => ["strong"], "text" => "猫ab"}
    b = %{"marks" => ["em"], "text" => "c🐈"}

    assert {:ok, [%{"text" => "猫", "marks" => ["strong"]}], [%{"text" => "🐈", "marks" => ["em"]}]} =
             Writing.split_content([a, b], "猫", "🐈")

    assert {:ok, "", [^a, ^b]} = Writing.split_content([a, b], "", "猫abc🐈")
    assert {:ok, "a", "c"} = Writing.split_content("abc", "a", "c")
    assert {:error, _} = Writing.split_content("abc", "ab", "bc")
    assert {:error, _} = Writing.split_content([a, b], "wrong", "")
  end
end
