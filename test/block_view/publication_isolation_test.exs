defmodule BlockView.PublicationIsolationTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest
  alias BlockView.Editor

  defmodule Title do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <h1 id={@id} data-published-title>{@block["attrs"]["content"]}</h1>
      """
    end
  end

  defmodule Book do
    def theme do
      send(self(), :resolved)
      %{base: "dark", classes: %{root: "book", heading: "chapter-title"}}
    end
  end

  setup do
    blocks = [
      %{
        "id" => "title",
        "type" => "heading",
        "attrs" => %{BlockView.Blocks.Heading.defaults() | "content" => "Chapter one"}
      },
      %{"id" => "body", "type" => "text", "attrs" => %{"content" => "Hello"}}
    ]

    %{document: %{"version" => 1, "blocks" => blocks}, registry: BlockView.builtins()}
  end

  test "publishing overrides stay out of inactive rows, View and Edit", %{
    document: document,
    registry: registry
  } do
    params = %{"editor_id" => "draft"}

    selected =
      Editor.new("draft", document, registry)
      |> Editor.handle("block_view:toggle", params)
      |> Editor.handle("block_view:select", Map.put(params, "id", "body"))

    assert selected.selected_id == "body"
    preview = Editor.handle(selected, "block_view:toggle", params)
    editing = Editor.handle(preview, "block_view:toggle", params)
    assert preview.mode == :view
    assert editing.mode == :edit

    for editor <- [selected, preview, editing] do
      reader_html =
        render_component(&BlockView.render/1,
          id: "published",
          registry: registry,
          document: editor.document,
          renderers: %{"heading" => Title}
        )

      assert reader_html =~ "data-published-title"
      editor_html = render_component(&BlockView.editor/1, editor: editor)
      refute editor_html =~ "data-published-title"
      assert editor_html =~ "bv-heading"
      assert editor.document == document
    end
  end

  test "resolves each reader once and keeps classes and replacements local", %{
    document: document,
    registry: registry
  } do
    args = [registry: registry, document: document, theme: Book]
    book = render_component(&BlockView.render/1, [id: "first"] ++ args)
    assert_received :resolved
    refute_received :resolved

    assert book
           |> LazyHTML.from_fragment()
           |> LazyHTML.query(
             "#first.book[data-bv-theme=dark] .bv-block.chapter-title .bv-heading"
           )
           |> LazyHTML.text()
           |> String.trim() == "Chapter one"

    refute book =~ "data-published-title"

    plain =
      render_component(
        &BlockView.render/1,
        [
          id: "second",
          headless: true,
          classes: %{root: "article", heading: "title"},
          renderers: %{"heading" => Title}
        ] ++ args
      )

    assert_received :resolved
    refute_received :resolved

    assert plain
           |> LazyHTML.from_fragment()
           |> LazyHTML.query(
             "#second.article[data-bv-reader=headless] > .title > #second-content-title[data-published-title]"
           )
           |> LazyHTML.text() == "Chapter one"

    refute plain =~
             ~r/data-bv[ =]|data-bv-theme|data-block-view|bv-list|bv-block|chapter-title|book/
  end

  test "empty readers still resolve and reject invalid options" do
    args = [id: "empty", document: BlockView.Document.empty(), registry: BlockView.builtins()]
    assert render_component(&BlockView.render/1, [theme: Book] ++ args) =~ "book"
    assert_received :resolved
    refute_received :resolved

    assert_raise ArgumentError, fn ->
      render_component(&BlockView.render/1, [renderers: %{"unknown" => Title}] ++ args)
    end
  end
end
