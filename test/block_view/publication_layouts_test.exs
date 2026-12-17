defmodule BlockView.PublicationLayoutsTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.{Editor, Layouts, Publication}

  defmodule Paragraph do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <p id={@id} data-custom-text>{@block["attrs"]["content"]}</p>
      """
    end
  end

  defmodule Section do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <article id={@id}>
        <Publication.children block={@block} publication={@publication} name="content" />
        <footer>
          <Publication.children block={@block} publication={@publication} name="footer" />
        </footer>
      </article>
      """
    end
  end

  defp registry do
    Map.merge(BlockView.builtins(), Layouts.blocks())
    |> Map.put("columns", Layouts.ResizableColumns)
  end

  defp layout(type, id, slots) do
    %{"type" => type, "id" => id, "attrs" => registry()[type].defaults(), "slots" => slots}
  end

  defp paragraph(id, text), do: %{"type" => "text", "id" => id, "attrs" => %{"content" => text}}

  defp section do
    grid =
      layout("grid", "grid", %{"content" => [paragraph("a", "First"), paragraph("b", "Second")]})

    layout("section", "chapter", %{"content" => [grid], "footer" => [paragraph("c", "Footer")]})
  end

  defp document(block), do: %{"version" => 2, "blocks" => [block]}

  defp reader(block, options \\ []) do
    args = [
      id: "news",
      document: document(block),
      registry: registry(),
      renderers: %{"text" => Paragraph}
    ]

    render_component(&BlockView.render/1, Keyword.merge(args, options))
    |> LazyHTML.from_fragment()
  end

  defp ids(tree, selector), do: LazyHTML.query(tree, selector) |> LazyHTML.attribute("id")

  test "public readers preserve nested order and classes with either default or custom sections" do
    document = document(section())

    for {overrides, selector} <- [
          {%{"text" => Paragraph}, "section [data-slot=footer]"},
          {%{"text" => Paragraph, "section" => Section}, "article > footer"}
        ] do
      tree = reader(section(), renderers: overrides, classes: %{text: "body"})

      assert ids(tree, ".body > [data-custom-text]") ==
               ~w(news-content-a news-content-b news-content-c)

      assert ids(tree, "[data-layout=grid] .body > p") == ~w(news-content-a news-content-b)
      assert tree |> LazyHTML.query(selector <> " .body > p") |> LazyHTML.text() == "Footer"
      assert ids(tree, selector <> " .body > p") == ["news-content-c"]
    end

    assert {:ok, ^document} = BlockView.Codec.load(document, registry())
  end

  test "an absent footer leaves no container and headless retains boundaries and IDs" do
    block = update_in(section(), ["slots"], &Map.delete(&1, "footer"))
    assert LazyHTML.query(reader(block), "[data-slot=footer]") |> Enum.empty?()
    tree = reader(block, headless: true)
    assert ids(tree, "section") == ["news-content-chapter"]
    assert ids(tree, "section > #news-content-grid > p") == ~w(news-content-a news-content-b)

    assert LazyHTML.query(tree, ".bv-layout, .bv-list, [data-layout], [data-slot]")
           |> Enum.empty?()
  end

  test "65/35 ratio is presentation only and resize handles stay out of readers" do
    columns =
      for id <- ~w(a b), do: layout("column", "col-#{id}", %{"content" => [paragraph(id, id)]})

    split =
      layout("columns", "split", %{"columns" => columns}) |> put_in(["attrs", "ratio"], "65")

    document = document(split)
    assert {:ok, ^document} = BlockView.Codec.load(document, registry())

    for options <- [[], [margin: false]] do
      tree = reader(split, options)
      assert [style] = LazyHTML.query(tree, "[data-ratio='65']") |> LazyHTML.attribute("style")
      assert style =~ "--bv-first: 65fr; --bv-second: 35fr"
      assert LazyHTML.query(tree, "[phx-hook], [role=separator]") |> Enum.empty?()
    end

    tree = reader(split, headless: true)
    assert ids(tree, "[data-custom-text]") == ~w(news-content-a news-content-b)

    assert LazyHTML.query(tree, "[style], [data-ratio], [phx-hook], [role=separator]")
           |> Enum.empty?()
  end

  test "a direct layout call without publication context retains its ordinary children" do
    tree =
      render_component(&Layouts.Section.render/1,
        block: section(),
        registry: registry(),
        editor_id: "direct",
        id: "parent",
        editing: false
      )
      |> LazyHTML.from_fragment()

    assert ids(tree, "#parent [data-slot] p") ==
             ~w(direct-content-a direct-content-b direct-content-c)
  end

  test "the same editor keeps nested lists and independent dispatch" do
    editor =
      Editor.new("author", document(section()), registry())
      |> Editor.handle("block_view:toggle", %{"editor_id" => "author"})

    assert ids(reader(section()), "[data-custom-text]") ==
             ~w(news-content-a news-content-b news-content-c)

    editor = Editor.handle(editor, "block_view:select", %{"editor_id" => "author", "id" => "a"})

    editor =
      Editor.handle(editor, "block_view:update", %{
        "editor_id" => "author",
        "id" => "a",
        "attrs" => %{"content" => "Revised"}
      })

    html = render_component(&BlockView.editor/1, editor: editor)

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("#author-slot-content-grid textarea")
           |> LazyHTML.text() == "Revised"

    assert html =~ "author-slot-content-grid"
    assert html =~ "author-slot-footer-chapter"
    refute html =~ "data-custom-text"
  end
end
