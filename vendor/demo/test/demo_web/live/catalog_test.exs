defmodule DemoWeb.CatalogTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "each registered type supports insertion, duplication and deletion", %{conn: conn} do
    {:ok, view, _} = live(conn, "/editor")

    for type <- ~w(text image heading divider callout) do
      click(view, "Add block")
      insert(view, type)
      [original] = ids(view)
      block_action(view, "main", "duplicate", original)
      assert [^original, copy] = ids(view)
      assert copy != original
      block_action(view, "main", "delete", copy)
      assert [^original] = ids(view)
      block_action(view, "main", "delete", original)
      assert ids(view) == []
    end
  end

  test "insert after, and adjust a callout without losing content", %{conn: conn} do
    {:ok, view, _} = live(conn, "/editor")
    click(view, "Start writing")
    click(view, "Add text")
    [a, b] = ids(view)
    view |> element("#main-open-menu-#{a}") |> render_click()
    insert(view, "callout")
    assert [^a, c, ^b] = ids(view)
    row = "[data-block-id='#{c}']"
    type_content(view, "Take care", row)
    block_action(view, "main", "settings", c)

    view
    |> form("form:has(select[name='attrs[tone]'])", attrs: %{tone: "warning"})
    |> render_submit()

    assert has_element?(view, "#{row} [data-tone='warning']")

    render_change(view, "block_view:update", %{
      "editor_id" => "main",
      "id" => c,
      "attrs" => %{"tone" => "invalid"}
    })

    assert has_element?(view, "#save[disabled]")
    click(view, "View")
    assert has_element?(view, "#{row} [data-tone='warning']", "Take care")
  end
end
