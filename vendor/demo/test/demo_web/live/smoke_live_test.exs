defmodule DemoWeb.SmokeLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "library version and connected counter", %{conn: conn} do
    {:ok, view, _} = live(conn, "/smoke")
    assert has_element?(view, "#version", to_string(Application.spec(:block_view, :vsn)))
    assert has_element?(view, "#count", "0")
    view |> element("#ping") |> render_click()
    assert has_element?(view, "#count", "1")
  end
end
