defmodule BlockView.MediaSourceTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Codec, Editor, Layouts, Operations}
  alias BlockView.Media.Source
  alias BlockView.Blocks.Image

  test "source formats are mutually exclusive" do
    assert {:ok, %{"url" => "", "asset_id" => "a_1"}} = Source.attrs({:asset, "a_1"})
    assert {:error, :invalid} = Source.attrs({:asset, "../a"})
    assert {:error, :invalid} = Source.attrs({:url, "/local"})
    assert {:ok, %{"url" => "https://example.org"}} = Source.attrs({:url, "https://example.org"})
    attrs = Map.put(Image.defaults(), "asset_id", "a_1")
    assert {:ok, ^attrs} = Image.validate(attrs)
    assert {:error, _} = Image.validate(%{attrs | "url" => "https://example.org"})
    assert {:error, _} = Image.validate(Map.put(attrs, "other", ""))

    for id <- [nil, "", "a/b", String.duplicate("a", 129)] do
      assert {:error, _} = Image.validate(%{attrs | "asset_id" => id})
    end
  end

  defmodule Custom do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <span data-preview={@media_urls[@block["attrs"]["asset_id"]]} />
      """
    end
  end

  defp registry,
    do:
      BlockView.builtins()
      |> Map.merge(Layouts.blocks())
      |> Map.merge(BlockView.Collections.Media.blocks())

  defp block(type, attrs) do
    %{"id" => type, "type" => type, "attrs" => Map.merge(registry()[type].defaults(), attrs)}
  end

  defp nested do
    legacy = %{"url" => "/legacy.png", "alt" => "Old photo"}
    managed = %{"url" => "", "asset_id" => "a", "alt" => "Photo"}

    children = [
      block("image", managed),
      block("gallery", %{"items" => [legacy, managed, %{managed | "asset_id" => "b"}]})
    ]

    section = Map.put(block("section", %{}), "slots", %{"content" => children})
    %{"version" => 2, "blocks" => [section]}
  end

  test "nested readers, custom renderers and editors resolve references without changing stored fields" do
    doc = nested()
    assert {:ok, ^doc} = Codec.load(doc, registry())
    assert [{"a", :image}, {"b", :image}] = Source.references(doc)
    urls = %{"a" => "/private/photo", "b" => "//untrusted"}
    opts = [document: doc, registry: registry(), id: "reader", media_urls: urls]

    editor = %{
      Editor.new("left", doc, registry())
      | mode: :edit,
        selected_id: "image",
        selected_ids: ["image"]
    }

    for html <- [
          render_component(&BlockView.render/1, opts),
          render_component(&BlockView.editor/1, editor: editor, media_urls: urls)
        ] do
      assert html =~ ~s(src="/legacy.png")
      assert html =~ ~s(src="/private/photo")
      assert html =~ "Unavailable media"
      refute html =~ "untrusted"
      refute html =~ ~s(value="/private/photo")
      refute html =~ "data-bv-media-action"
    end

    assert render_component(&BlockView.render/1, [renderers: %{"image" => Custom}] ++ opts) =~
             ~s(data-preview="/private/photo")

    assert render_component(&BlockView.render/1, Keyword.delete(opts, :media_urls)) =~
             "Unavailable media"
  end

  test "a nested gallery form retains references while editing alternative text" do
    doc = nested()
    path = ["blocks", Access.at(0), "slots", "content", Access.at(1), "attrs", "items"]
    updated = put_in(doc, path ++ [Access.at(1), "alt"], "New description")

    form =
      get_in(updated, path)
      |> Enum.with_index()
      |> Map.new(fn {item, i} -> {Integer.to_string(i), item} end)

    assert {:ok, ^updated} =
             Operations.apply(doc, {:update, "gallery", %{"items" => form}}, registry())

    for invalid <- [%{"asset_id" => nil}, %{"url" => "/second.png"}, %{"other" => "x"}] do
      bad = update_in(form["1"], &Map.merge(&1, invalid))

      assert {:error, _} =
               Operations.apply(doc, {:update, "gallery", %{"items" => bad}}, registry())
    end
  end

  test "only an explicit clear removes an ID and a URL-only document retains its exact shape" do
    for type <- ~w(image audio file video) do
      legacy = %{"version" => 1, "blocks" => [block(type, %{"url" => "https://example.org"})]}
      assert {:ok, ^legacy} = Codec.load(legacy, registry())
      doc = %{"version" => 1, "blocks" => [block(type, %{"asset_id" => "a"})]}
      assert {:ok, ^doc} = Codec.load(doc, registry())
      assert [{_, kind}] = Source.references(doc)
      assert Atom.to_string(kind) == type

      assert {:error, _} =
               Operations.apply(
                 doc,
                 {:update, type, %{"url" => "https://example.org"}},
                 registry()
               )

      assert {:error, _} =
               Operations.apply(doc, {:update, type, %{"asset_id" => nil}}, registry())

      assert {:ok, ^legacy} =
               Operations.apply(
                 doc,
                 {:update, type, %{"asset_id" => nil, "url" => "https://example.org"}},
                 registry()
               )

      assert {:ok, cleared} =
               Operations.apply(
                 doc,
                 {:update, type, %{"asset_id" => nil, "url" => ""}},
                 registry()
               )

      assert cleared["blocks"] == [block(type, %{})]

      html =
        render_component(&BlockView.render/1,
          document: doc,
          id: "page",
          registry: registry(),
          media_urls: %{"a" => "/preview/a"}
        )

      assert html =~ "/preview/a"
    end
  end
end
