defmodule BlockView.PickerMetadataTest do
  use ExUnit.Case, async: true
  use Phoenix.Component
  import Phoenix.LiveViewTest
  alias BlockView.{Editor, Layouts, Writing}

  defmodule Card do
    use BlockView.Block

    block "Pricing card" do
      field(:title, :string)
    end

    @impl true
    def metadata,
      do:
        Map.merge(super(), %{
          category: "Commerce",
          keywords: ["subscription"],
          thumbnail: "/card.svg"
        })
  end

  test "category counts, images, icons and anchors follow the entries" do
    entry = %{
      type: "card",
      label: "Card",
      category: "Commerce",
      keywords: ["subscription"],
      description: "A plan",
      thumbnail: "/card.svg",
      icon: "pricing"
    }

    catalog = [entry, %{entry | type: "plan", label: "Plan", thumbnail: nil}]

    for {panel, anchor} <- [menu_before: "before", menu: "after"] do
      html =
        render_component(&BlockView.Margin.Controls.picker/1,
          catalog: catalog,
          editor: %{id: "a", panel: panel, selected_id: "row"}
        )
        |> LazyHTML.from_fragment()

      assert LazyHTML.query(html, "[data-category=Commerce] span") |> LazyHTML.text() == "2"

      assert LazyHTML.query(
               html,
               ~s([role=option][aria-label=Card][phx-value-#{anchor}_id=row] img[alt=""])
             )
             |> LazyHTML.attribute("src") == ["/card.svg"]

      assert LazyHTML.query(html, "[aria-label=Plan] svg path") |> LazyHTML.attribute("d") ==
               ["M3 3h9l9 9-9 9-9-9ZM8 8h.1"]

      assert LazyHTML.query(html, "[aria-label=Plan] small") |> LazyHTML.text() == "A plan"
    end
  end

  defp custom(assigns) do
    ~H"""
    <BlockView.editor editor={@editor} margin={false}>
      <:menu :let={menu}>
        <span :for={{type, label} <- menu.entries} data-entry={type}>{label}</span>
        <span :for={{type, label} <- menu.matches} data-match={type}>{label}</span>
      </:menu>
    </BlockView.editor>
    """
  end

  test "classic search and custom menu tuples include keyword matches" do
    registry = Map.put(BlockView.builtins(), "card", Card)
    editor = Editor.new("demo", BlockView.Document.empty(), registry)
    editor = %{editor | mode: :edit, panel: :menu, query: "SUBSCRIPTION commerce"}

    assert render_component(&BlockView.editor/1, editor: editor, margin: false) =~
             ~s(phx-value-type="card")

    html = render_component(&custom/1, editor: editor)
    assert html =~ ~s(data-entry="heading")
    assert html =~ ~s(data-match="card">Pricing card)
    refute html =~ ~s(data-match="heading")
  end

  test "a search match cannot bypass a columns slot" do
    registry = Map.put(Layouts.blocks(), "card", Card)
    column = %{"id" => "child", "type" => "column", "attrs" => registry["column"].defaults()}

    parent = %{
      "id" => "root",
      "type" => "columns",
      "attrs" => registry["columns"].defaults(),
      "slots" => %{"columns" => [column]}
    }

    document = %{"version" => 2, "blocks" => [parent]}
    editor = Editor.new("demo", document, registry)
    editor = %{editor | mode: :edit, panel: :menu, selected_id: "child", query: "subscription"}
    assert [%{type: "column"}] = Writing.catalog(editor)
    refute render_component(&custom/1, editor: editor) =~ ~s(data-entry="card")

    for key <- ~w(after_id before_id) do
      next =
        Editor.handle(editor, "block_view:insert", %{
          "editor_id" => "demo",
          "type" => "card",
          key => "child"
        })

      assert next.document == document
    end
  end
end
