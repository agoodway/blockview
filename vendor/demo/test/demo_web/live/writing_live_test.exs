defmodule DemoWeb.WritingLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "the native fallback edits through the existing form", %{conn: conn} do
    {:ok, view, _} = live(conn, "/writing")
    view |> form("#writer-form-a", attrs: %{content: "Native <text>"}) |> render_change()
    view |> element("#writer-toggle") |> render_click()
    assert has_element?(view, ".bv-text", "Native <text>")
    refute has_element?(view, "[phx-hook=BlockViewWriting]")
  end

  test "rejected changes do not mutate or remove the selected text", %{conn: conn} do
    {:ok, view, _} = live(conn, "/writing")

    for {event, attrs} <- [
          {"split", %{"before" => "stale", "after" => ""}},
          {"remove_empty", %{}},
          {"transform", %{"type" => "heading", "attrs" => %{"level" => "script"}}},
          {"transform", %{"type" => "unregistered", "attrs" => %{}}}
        ] do
      render_hook(
        view,
        "block_view:" <> event,
        Map.merge(%{"editor_id" => "writer", "id" => "a"}, attrs)
      )

      assert has_element?(view, "[role=alert]")
    end

    view |> element("#writer-toggle") |> render_click()
    assert has_element?(view, ".bv-text", "Hello")
  end
end
