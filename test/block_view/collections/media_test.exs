defmodule BlockView.Collections.MediaTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Document, Operations, Registry}
  alias BlockView.Collections.Media
  alias BlockView.Collections.Media.{Audio, Video, Gallery}

  test "editing preserves a leading blank line" do
    html = render(Audio, %{Audio.defaults() | "transcript" => "\nDetails"}, true)

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("textarea")
           |> Enum.at(0)
           |> LazyHTML.text() == "\nDetails"
  end

  test "opt-in catalog inserts, edits and round trips in a flat document" do
    assert Enum.sort(Map.keys(Media.blocks())) == ~w(audio file gallery video)
    {:ok, registry} = BlockView.builtins() |> Map.merge(Media.blocks()) |> Registry.new()

    doc =
      Enum.reduce(Media.blocks(), Document.empty(), fn {type, module}, doc ->
        {:ok, doc} = Operations.apply(doc, {:insert, type, nil}, registry)
        block = List.last(doc["blocks"])
        refute render(module, block["attrs"]) =~ ~r/ (src|href)=/
        html = render(module, block["attrs"], true)
        assert html =~ ~s(name="attrs[)
        assert html =~ ~s(<label for="doc-content-a-)
        refute html =~ "<form"

        {:ok, doc} =
          Operations.apply(
            doc,
            {:update, block["id"], attrs(module, "https://cdn.example/a?x=1&y=2")},
            registry
          )

        doc
      end)

    assert {:ok, ^doc} = doc |> Jason.encode!() |> Jason.decode!() |> Codec.load(registry)
  end

  test "bad sources fail validation and never become links even during direct rendering" do
    for module <- Map.values(Media.blocks()),
        url <- [
          "javascript:alert(1)",
          "data:text/html,x",
          "blob:https://example.org/x",
          "//evil.example/x",
          "/\\evil",
          "/../x",
          "/%2fhost",
          "http://a",
          "https://",
          "https://a@b",
          "https://a b",
          "https://a\nx",
          nil,
          <<255>>
        ] do
      attrs = attrs(module, url)
      assert {:error, _} = module.validate(attrs)
      refute render(module, attrs) =~ ~r/ (src|href)=/
    end

    assert {:error, %{"captions" => _}} =
             Video.validate(%{Video.defaults() | "captions" => "data:text/vtt,hi"})

    assert {:error, _} = Audio.validate(Map.put(Audio.defaults(), "html", "x"))
    assert {:error, _} = Audio.validate(%{Audio.defaults() | "transcript" => %{}})
  end

  test "players expose native controls, accessible names and escaped transcript" do
    for {type, module} <- [{"video", Video}, {"audio", Audio}] do
      attrs = %{
        attrs(module, "/media/clip")
        | "title" => "A & B",
          "transcript" => "<script>bad</script>"
      }

      html = render(module, attrs)
      assert html =~ "<#{type}"
      assert html =~ "controls"
      assert html =~ ~s(aria-label="A &amp; B")
      assert html =~ ~s(href="/media/clip")
      assert html =~ "&lt;script&gt;"
      refute html =~ ~r/autoplay|<input|<textarea|<script/
    end

    html = render(Video, %{attrs(Video, "/demo.mp4") | "captions" => "/demo.vtt"})
    assert html =~ ~s(kind="captions")
    assert html =~ ~s(src="/demo.vtt")
  end

  test "download fallback and user label are safe" do
    attrs = attrs(Media.File, "/files/example.pdf")
    assert render(Media.File, attrs) =~ "Download file"
    html = render(Media.File, %{attrs | "label" => "<report>"})
    assert html =~ ~s(<a download)
    assert html =~ "&lt;report&gt;"
  end

  test "gallery preserves numeric form order, removes empty rows and validates nested attributes" do
    rows =
      for i <- 0..11,
          into: %{},
          do: {Integer.to_string(i), %{"url" => "/#{i}", "alt" => ~s(" <#{i}>)}}

    assert {:ok, %{"items" => items} = attrs} = Gallery.validate(%{"items" => rows})
    assert Enum.map(items, & &1["url"]) == Enum.map(0..11, &"/#{&1}")
    assert render(Gallery, attrs) =~ ~s(alt="&quot; &lt;1&gt;")
    assert render(Gallery, attrs, true) =~ ~s(name="attrs[items][11][url]")
    cleared = Map.put(rows, "0", %{"url" => "", "alt" => ""})
    assert {:ok, %{"items" => rest}} = Gallery.validate(%{"items" => cleared})
    assert rest == tl(items)

    for bad <- [
          items ++ items,
          [nil],
          [%{"url" => "/a"}],
          [Map.put(hd(items), "onclick", "x")],
          Map.delete(rows, "0")
        ] do
      assert {:error, _} = Gallery.validate(%{"items" => bad})
    end
  end

  defp attrs(Gallery, url), do: %{"items" => [%{"url" => url, "alt" => "Example"}]}
  defp attrs(module, url), do: %{module.defaults() | "url" => url}

  defp render(module, attrs, editing \\ false) do
    render_component(&module.render/1,
      id: "doc-content-a",
      editor_id: "doc",
      block: %{"id" => "a", "attrs" => attrs},
      editing: editing
    )
  end
end
