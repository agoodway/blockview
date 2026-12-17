defmodule BlockView.PublicationMediaTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Collections.Media

  defp block(type, attrs), do: %{"id" => type, "type" => type, "attrs" => attrs}

  defp document do
    %{
      "version" => 1,
      "blocks" => [
        block("gallery", %{"items" => [%{"url" => "/sea.jpg", "alt" => "Calm sea"}]}),
        block("audio", %{"url" => "/waves.mp3", "title" => "Listen", "transcript" => "Soft waves"}),
        block("video", %{
          "url" => "/waves.mp4",
          "title" => "Watch",
          "captions" => "/en.vtt",
          "transcript" => "The tide rises"
        }),
        block("text", %{
          "content" => [
            %{"text" => "Visit", "marks" => ["link:https://example.com"]},
            %{"text" => "Code", "marks" => ["code"]},
            %{"text" => "Color", "marks" => ["color:pine"]},
            %{"text" => "Highlight", "marks" => ["highlight:plum"]}
          ]
        })
      ]
    }
  end

  defp registry, do: Map.merge(Media.blocks(), BlockView.Writing.blocks())

  defp reader(options) do
    render_component(
      &BlockView.render/1,
      options ++ [id: "page", registry: registry(), document: document()]
    )
    |> LazyHTML.from_fragment()
  end

  defp attr(tree, selector, name),
    do: tree |> LazyHTML.query(selector) |> LazyHTML.attribute(name)

  defp text(tree, selector), do: tree |> LazyHTML.query(selector) |> LazyHTML.text()

  test "headless retains native controls, alternative text, captions, transcript and authored marks" do
    document = document()
    assert {:ok, ^document} = BlockView.Codec.load(document, registry())
    tree = reader(headless: true)
    assert attr(tree, "#page", "data-bv-reader") == ["headless"]
    assert attr(tree, "ul[aria-label] img", "alt") == ["Calm sea"]
    assert attr(tree, "audio[controls], video[controls]", "aria-label") == ["Listen", "Watch"]
    assert attr(tree, "track[kind=captions]", "src") == ["/en.vtt"]
    assert text(tree, "#page-content-audio details p") == "Soft waves"
    assert text(tree, "#page-content-video details p") == "The tide rises"
    assert attr(tree, "a", "href") == ["/waves.mp3", "/waves.mp4", "https://example.com"]
    assert text(tree, "code") == "Code"
    assert text(tree, "[data-bv-color=pine]") == "Color"
    assert text(tree, "[data-bv-highlight=plum]") == "Highlight"
    assert attr(tree, "*", "style") == []
  end

  test "styled readers, direct components and headless editor keep their media styles" do
    editor = BlockView.Editor.new("ed", document(), registry())

    preview =
      render_component(&BlockView.editor/1, editor: editor, headless: true)
      |> LazyHTML.from_fragment()

    for tree <- [reader([]), reader(margin: false), preview] do
      assert attr(tree, "img", "style") == ["max-width: 100%; height: auto"]
      assert attr(tree, "audio, video", "style") == ["max-width: 100%", "max-width: 100%"]

      assert attr(tree, "details p", "style") == [
               "white-space: pre-wrap",
               "white-space: pre-wrap"
             ]
    end

    audio = Enum.at(document()["blocks"], 1)
    html = render_component(&Media.Audio.render/1, block: audio, editing: false, id: "audio")
    assert html =~ ~s(style="max-width: 100%")
  end
end
