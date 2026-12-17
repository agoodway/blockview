defmodule Demo.PublicationsTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias Demo.Publications
  alias DemoWeb.Blocks.PublicationFigure

  test "the seven journal readers share a registry and only the app replaces images" do
    readers = Publications.all()
    assert Enum.map(readers, & &1.key) == ~w(open editorial docs marketing minimal app headless)
    assert hd(readers).options == %{}
    assert List.last(readers).options == %{headless: true}

    registry = Demo.Catalog.journal_registry()
    themes = Enum.map(readers, &BlockView.PublicationTheme.resolve!(&1.options, registry))

    assert Enum.map(themes, & &1.root_class) ==
             [
               nil,
               "book-reader",
               "docs-reader",
               "marketing-reader",
               "minimal-reader",
               "app-reader",
               nil
             ]

    for {reader, theme} <- Enum.zip(readers, themes) do
      if reader.key == "app" do
        assert theme.renderers == %{"image" => PublicationFigure}
      else
        assert theme.renderers == %{}
      end
    end
  end

  test "the figure retains the id, validated URL and escaped alternative text and caption" do
    html =
      figure(%{"url" => "/images/kalsoy.png", "alt" => "<tree>", "caption" => "<b>Forest</b>"})

    assert html =~ ~s(id="reader-content-image")
    assert html =~ ~s(src="/images/kalsoy.png")
    assert html =~ ~s(alt="&lt;tree&gt;")
    assert html =~ "Figure"
    assert html =~ "&lt;b&gt;Forest&lt;/b&gt;"

    assert [_] =
             LazyHTML.from_fragment(html)
             |> LazyHTML.query("[data-publication-figure]")
             |> Enum.to_list()
  end

  test "decorative images have an empty alt and no spurious caption" do
    html = figure(%{"url" => "https://example.org/card.png"})
    assert html =~ ~s(alt="")
    refute html =~ "<figcaption"
    refute html =~ "Figure"
  end

  test "empty images retain their id without requesting a missing source" do
    html = figure(%{})
    assert html =~ ~s(id="reader-content-image")
    refute html =~ "<img"
  end

  defp figure(attrs) do
    block = %{"attrs" => Map.merge(DemoWeb.Blocks.JournalImage.defaults(), attrs)}
    render_component(&PublicationFigure.render/1, id: "reader-content-image", block: block)
  end
end
