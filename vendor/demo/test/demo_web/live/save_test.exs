defmodule DemoWeb.SaveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers
  alias Demo.Store

  setup do
    %{id: BlockView.Document.new_id()}
  end

  test "save persists only document data, then reload and preview", %{conn: conn, id: id} do
    {:ok, view, _} = live(conn, "/editor/#{id}")
    assert ids(view) == []
    click(view, "Start writing")
    type_content(view, "Hello!")
    [block_id] = ids(view)
    view |> element("#save") |> render_click()
    assert has_element?(view, "[role=status]", "Saved")
    assert has_element?(view, "a[href='/preview/#{id}'][target=_blank]", "Preview")

    assert Jason.decode!(Store.get(id)) == %{
             "version" => 1,
             "blocks" => [
               %{"type" => "text", "id" => block_id, "attrs" => %{"content" => "Hello!"}}
             ]
           }

    {:ok, fresh, _} = live(conn, "/editor/#{id}")
    assert ids(fresh) == [block_id]
    assert has_element?(fresh, "[data-block-id]", "Hello!")
    {:ok, preview, _} = live(conn, "/preview/#{id}")
    assert has_element?(preview, "main", "Hello!")
    refute has_element?(preview, "button, form, [phx-hook], textarea")
  end

  test "preview renders the host callout with its saved tone and escaped content", %{
    conn: conn,
    id: id
  } do
    {:ok, view, _} = live(conn, "/editor/#{id}")
    click(view, "Add block")
    insert(view, "callout")
    type_content(view, "Read <strong>carefully</strong>")
    [id_of_callout] = ids(view)
    block_action(view, "main", "settings", id_of_callout)

    view
    |> form("form:has(select[name='attrs[tone]'])", attrs: %{tone: "warning"})
    |> render_submit()

    view |> element("#save") |> render_click()

    {:ok, preview, _} = live(conn, "/preview/#{id}")
    assert has_element?(preview, "aside[data-tone='warning']", "Read <strong>carefully</strong>")
    refute has_element?(preview, "aside strong, form, button")
  end

  test "host can deny all changes even for forged events", %{conn: conn, id: id} do
    conn = init_test_session(conn, %{"can_edit" => false})
    {:ok, view, _} = live(conn, "/editor/#{id}")
    refute has_element?(view, "#save")
    render_click(view, "block_view:toggle", %{"editor_id" => "main"})
    render_click(view, "block_view:insert", %{"editor_id" => "main", "type" => "text"})
    render_click(view, "save")
    assert ids(view) == []
    assert Store.get(id) == nil
  end

  test "a failed load never overwrites the original document", %{conn: conn, id: id} do
    for bytes <- [
          "{",
          ~s({"version":1,"blocks":[{"id":"a","type":"text","attrs":{"content":"Hi"}},{"id":"b","type":"unknown","attrs":{}}]})
        ] do
      Store.put(id, bytes)
      {:ok, view, _} = live(conn, "/editor/#{id}")
      assert has_element?(view, "[role=alert]", "Unable to load")
      assert has_element?(view, "#save[disabled]")
      render_click(view, "save")
      assert Store.get(id) == bytes
      {:ok, preview, _} = live(conn, "/preview/#{id}")
      assert has_element?(preview, "[role=alert]", "Unable to load")
    end
  end

  test "pending validation errors block a forged save", %{conn: conn, id: id} do
    {:ok, view, _} = live(conn, "/editor/#{id}")
    click(view, "Start writing")
    type_content(view, String.duplicate("x", 10_001))
    assert has_element?(view, "#save[disabled]")
    render_click(view, "save")
    assert Store.get(id) == nil
    type_content(view, "Fixed")
    view |> element("#save") |> render_click()
    assert Store.get(id) =~ "Fixed"
  end
end
