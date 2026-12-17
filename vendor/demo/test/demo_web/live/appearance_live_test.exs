defmodule DemoWeb.AppearanceLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "the host can switch modes and keep edits with the document toolbar hidden", %{conn: conn} do
    {:ok, view, _} = live(conn, "/appearance")
    click(view, "No toolbar", ".masthead")
    refute has_element?(view, ".bv-toolbar")
    assert has_element?(view, "#journal [phx-hook=BlockViewHistory]")
    block_action(view, "journal", "select", "note")
    type_content(view, "Low tide", "#journal")
    click(view, "View", ".masthead")
    assert has_element?(view, "#journal[data-editing=false]", "Low tide")
    refute has_element?(view, ".bv-toolbar")
    click(view, "Edit", ".masthead")
    assert has_element?(view, "#journal[data-editing=true] [data-bv-grip]")
    click(view, "Light", ".masthead")
    assert has_element?(view, "#journal .bv-toolbar")
    assert has_element?(view, "#journal", "Low tide")
  end

  test "custom controls edit the shared draft without exposing the default toolbar", %{conn: conn} do
    {:ok, view, _} = live(conn, "/appearance")
    assert has_element?(view, "#journal[data-bv-theme=dark]")
    click(view, "Custom HEEx", ".masthead")
    assert has_element?(view, "#journal[data-bv-headless]")
    refute has_element?(view, ".bv-toolbar, .bv-actions")

    click(view, "Append", "#journal")
    click(view, "New heading", "#journal")
    assert ["title", "note", id] = ids(view)
    row = "#journal-row-#{id}"
    view |> form("#{row} .bv-content form", attrs: %{content: "<Final stop>"}) |> render_change()
    click(view, "Format", row)
    view |> form("#{row} .bv-settings", attrs: %{level: "h3"}) |> render_change()
    click(view, "Done", row)
    click(view, "Move up", row)
    assert ["title", ^id, "note"] = ids(view)
    click(view, "Read", "#journal")
    click(view, "Light", ".masthead")
    assert has_element?(view, "#journal[data-bv-theme=light] h3", "<Final stop>")
    refute has_element?(view, "#journal form")
  end
end
