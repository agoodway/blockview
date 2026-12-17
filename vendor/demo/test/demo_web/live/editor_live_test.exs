defmodule DemoWeb.EditorLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "author text and return to view mode", %{conn: conn} do
    {:ok, view, _} = live(conn, "/editor")
    assert ids(view) == []
    click(view, "Start writing")
    type_content(view, "Hello")
    click(view, "View")
    assert has_element?(view, "[data-block-id]", "Hello")
    refute has_element?(view, "textarea, [data-block-id] button, form")
  end

  test "margin actions reorder, duplicate and delete", %{conn: conn} do
    {:ok, view, _} = live(conn, "/editor")
    click(view, "Start writing")
    click(view, "Add text")
    [a, b] = ids(view)
    block_action(view, "main", "move", b, %{direction: "up"})
    assert ids(view) == [b, a]
    block_action(view, "main", "move", b, %{direction: "down"})
    assert ids(view) == [a, b]
    block_action(view, "main", "duplicate", b)
    assert [^a, ^b, c] = ids(view)
    block_action(view, "main", "delete", c)
    assert ids(view) == [a, b]
  end

  test "same block ID in two editors has independent selection and content", %{conn: conn} do
    {:ok, view, _} = live(conn, "/two-editors")
    for side <- ["left", "right"], do: assert(ids(view, "##{side}") == ["title", "a"])
    block_action(view, "left", "select", "a")
    type_content(view, "Left only", "#sheet-left")
    refute has_element?(view, "#sheet-right textarea")
    block_action(view, "right", "select", "a")
    type_content(view, "Right only", "#sheet-right")
    for side <- ["#sheet-left", "#sheet-right"], do: click(view, "View", side)
    assert has_element?(view, "#sheet-left [data-block-id]", "Left only")
    assert has_element?(view, "#sheet-right [data-block-id]", "Right only")
  end

  test "stale saves keep the winner and the local draft in editor and layouts", %{conn: conn} do
    id = BlockView.Document.new_id()

    for {path, key, scope} <- [{"/editor/", id, "main"}, {"/layouts/", {:layouts, id}, "page"}] do
      Demo.Store.put(key, JSON.encode!(Demo.Documents.seed()))
      {:ok, first, _} = live(conn, path <> id)
      {:ok, second, _} = live(conn, path <> id)

      for {view, text} <- [{first, "Winner"}, {second, "Draft"}] do
        target = %{"editor_id" => scope, "id" => "a"}
        render_hook(view, "block_view:toggle", target)
        render_hook(view, "block_view:select", target)
        render_hook(view, "block_view:update", Map.put(target, "attrs", %{"content" => text}))
        render_click(view, "save")
      end

      assert has_element?(second, "[role=status]", "newer version")
      render_hook(second, "block_view:toggle", %{editor_id: scope})
      assert has_element?(second, "##{scope} [data-block-id]", "Draft")
      assert Demo.Store.get(key) =~ "Winner"
    end
  end

  test "visitors can answer displayed forms without gaining edit access", %{conn: conn} do
    id = BlockView.Document.new_id()

    block = %{
      "id" => "ask",
      "type" => "form",
      "attrs" => BlockView.Collections.Interactive.Form.defaults()
    }

    bytes = JSON.encode!(%{"version" => 1, "blocks" => [block]})

    for {path, key} <- [
          {"/editor/", id},
          {"/layouts/", {:layouts, id}},
          {"/journal/", {:journal, id}}
        ] do
      Demo.Store.put(key, bytes)
      {:ok, view, _} = live(init_test_session(conn, %{"can_edit" => false}), path <> id)
      view |> form("form[phx-submit=block_view_response]", answer: "Hi") |> render_submit()
      assert has_element?(view, "[role=status]", "Response received")
      refute has_element?(view, "#save")
      assert Demo.Store.get(key) == bytes
    end

    {:ok, view, _} = live(conn, "/journal/" <> id)
    view |> form("form[phx-submit=block_view_response]", answer: "Hi") |> render_submit()
    assert has_element?(view, "[role=status]", "Response received")
  end
end
