defmodule DemoWeb.EngineTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "writing commands share the host dispatch and one active form", %{conn: conn} do
    {:ok, view, _} = live(conn, "/editor/writing")
    click(view, "Start writing")
    [a] = ids(view)
    send_event(view, "transform", %{id: a, type: "heading", attrs: %{level: "h1"}})
    assert has_element?(view, "input[name='attrs[content]']")
    send_event(view, "update", %{id: a, attrs: %{content: "Title"}})
    send_event(view, "split", %{id: a, before: "Title", after: ""})
    assert [^a, b] = ids(view)
    assert has_element?(view, "h1", "Title")
    assert has_element?(view, "[data-block-id='#{b}'] textarea")
    send_event(view, "navigate", %{id: b, direction: "up"})
    assert has_element?(view, "[data-block-id='#{a}'] input[name='attrs[content]']")
    refute has_element?(view, "textarea")
    send_event(view, "navigate", %{id: a, direction: "down"})
    send_event(view, "remove_empty", %{id: b})
    assert ids(view) == [a]
    click(view, "Undo")
    assert has_element?(view, "[data-block-id='#{b}'] textarea")
    click(view, "Select all blocks")
    click(view, "Cut blocks")
    assert ids(view) == []
    click(view, "Paste blocks")
    assert [c, d] = ids(view)
    assert Enum.uniq([a, b, c, d]) == [a, b, c, d]
    assert has_element?(view, "h1", "Title")
  end

  defp send_event(view, name, params) do
    render_hook(view, "block_view:" <> name, Map.put(params, :editor_id, "main"))
  end
end
