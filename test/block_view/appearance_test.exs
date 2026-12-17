defmodule BlockView.AppearanceTest do
  use ExUnit.Case, async: true
  use Phoenix.Component
  import Phoenix.LiveViewTest
  alias BlockView.Editor

  setup do
    blocks =
      for {type, module} <- [
            {"heading", BlockView.Blocks.Heading},
            {"text", BlockView.Blocks.Text}
          ] do
        %{"id" => type, "type" => type, "attrs" => module.defaults()}
      end

    editor = Editor.new("book", %{"version" => 1, "blocks" => blocks}, BlockView.builtins())
    %{editor: send_event(editor, "toggle")}
  end

  defp send_event(editor, event, params \\ %{}) do
    Editor.handle(editor, "block_view:" <> event, Map.put(params, "editor_id", editor.id))
  end

  defp custom(assigns) do
    ~H"""
    <BlockView.editor
      editor={@editor}
      show_toolbar={Map.get(assigns, :show_toolbar, true)}
      label="Book"
      root_hook="Writing"
      sortable
    >
      <:toolbar :let={bar}>
        <span>{bar.editor.id} {if bar.editing, do: "draft", else: "preview"}</span>
      </:toolbar>
      <:row_actions :let={row}>
        <button
          data-owner={row.editor.id}
          data-target={row.block["id"]}
          disabled={row.first}
          aria-pressed={to_string(row.selected)}
        >
          {row.label} {length(row.settings)} {if row.last, do: "last"} {if row.sortable,
            do: "sortable"}
        </button>
      </:row_actions>
      <:menu :let={menu}>
        <button phx-click={menu.close} data-after={menu.after_id} data-before={menu.before_id}>
          {menu.editor.id} {menu.query} {length(menu.matches)} of {length(menu.entries)}
        </button>
      </:menu>
      <:settings :let={panel}>
        <button type="button" phx-click={panel.close}>
          {panel.editor.id} {panel.block["id"]} {hd(panel.settings).label}
        </button>
      </:settings>
    </BlockView.editor>
    """
  end

  defp select(html, selector) do
    html
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.text()
    |> String.trim()
  end

  test "hiding a custom toolbar preserves the other slots", %{editor: editor} do
    html = render_component(&custom/1, editor: editor, show_toolbar: false)
    refute html =~ "book draft"
    refute html =~ "Document toolbar"
    assert select(html, "[data-owner=book][data-target=text]") == "Text 0 last sortable"
  end

  test "toolbar and row slots receive scoped state, with independent hooks", %{editor: editor} do
    html = render_component(&custom/1, editor: send_event(editor, "select", %{"id" => "heading"}))
    assert select(html, "#book[phx-hook=Writing][aria-label=Book] > span") == "book draft"

    assert select(
             html,
             "#book-list[phx-hook=BlockViewSortable] [data-target=heading][disabled][aria-pressed=true]"
           ) =~ "Heading 2"

    assert select(html, "[data-owner=book][data-target=text][aria-pressed=false]") ==
             "Text 0 last sortable"

    refute html =~ "Move up"
    refute html =~ "Add block"

    view = render_component(&custom/1, editor: send_event(editor, "toggle"))
    assert view =~ "book preview"
    refute view =~ "<button"
  end

  test "menu replaces both append and insert-after choices with filtered entries", %{
    editor: editor
  } do
    append = render_component(&custom/1, editor: send_event(editor, "menu"))
    refute append =~ "data-after"
    refute append =~ "Search blocks"
    assert select(append, "#book-menu button") =~ "4 of 4"

    filtered =
      editor |> send_event("menu", %{"id" => "text"}) |> send_event("search", %{"query" => "HEA"})

    html = render_component(&custom/1, editor: filtered)
    assert select(html, "#book-row-text button[data-after=text]") == "book HEA 1 of 4"
    refute html =~ "Search blocks"
  end

  test "custom settings keep the separate scoped form and replace its fields", %{editor: editor} do
    html =
      render_component(&custom/1, editor: send_event(editor, "settings", %{"id" => "heading"}))

    assert select(
             html,
             ~s(form[phx-value-id=heading][phx-change="block_view:update"].bv-settings)
           ) == "book heading Level"

    assert html =~ "block_view:close"
    refute html =~ "<select"

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("form input[name=editor_id]")
           |> LazyHTML.attribute("value") == ["book", "book"]
  end

  test "headless retains selected forms and alerts while suppressing unsupplied chrome", %{
    editor: editor
  } do
    for panel <- ["settings", "menu"] do
      state = send_event(editor, panel, %{"id" => "heading"})

      html =
        render_component(&BlockView.editor/1,
          editor: %{state | errors: %{"level" => "Choose a level"}},
          headless: true
        )

      assert html =~ "data-bv-headless"
      assert select(html, "[role=alert]") =~ "Choose a level"
      assert html =~ "book-form-heading"
      refute html =~ "data-bv-theme"
      refute html =~ "<button"
      refute html =~ "bv-panel"
      refute html =~ "bv-settings"
    end
  end

  test "a single slot leaves other defaults intact and display supports the same theme", %{
    editor: editor
  } do
    assigns = %{editor: send_event(editor, "menu")}

    html =
      rendered_to_string(~H"""
      <BlockView.editor editor={@editor} theme="dark">
        <:toolbar>Custom bar</:toolbar>
      </BlockView.editor>
      """)

    assert select(html, "#book[data-bv-theme=dark]") =~ "Custom bar"
    assert html =~ "Move down"
    assert html =~ "Search blocks"

    assert render_component(&BlockView.render/1,
             id: "reader",
             registry: editor.registry,
             document: editor.document,
             theme: "dark"
           ) =~ ~s(data-bv-theme="dark")
  end

  test "a nested selection keeps its row slot, sibling position and independent list hook" do
    registry = Map.merge(BlockView.builtins(), BlockView.Layouts.blocks())

    editor =
      Editor.new("book", BlockView.Document.empty(), registry)
      |> send_event("toggle")
      |> Editor.transact([{:insert, "section", nil}])

    section = editor.selected_id
    editor = Editor.transact(editor, [{:insert_into, "text", {section, "content"}}])
    html = render_component(&custom/1, editor: editor)

    selector =
      ~s([data-slot=content][phx-hook=BlockViewTreeSortable] [data-target="#{editor.selected_id}"][disabled][aria-pressed=true])

    assert select(html, selector) =~ "Text 0 last sortable"
    assert select(html, ".bv-actions") == ""
  end

  test "custom menus can search and insert before a row", %{editor: editor} do
    state =
      editor
      |> send_event("menu", %{"id" => "text", "before" => true})
      |> send_event("search", %{"query" => "HEA"})

    html = render_component(&custom/1, editor: state)

    assert select(html, "#book-row-text button[data-before=text]:not([data-after])") ==
             "book HEA 1 of 4"
  end
end
