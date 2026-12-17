defmodule DemoWeb.InteractiveLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  setup %{conn: conn} do
    {:ok, view, _} = live(conn, "/interactive")
    %{view: view}
  end

  test "host receives escaped answers independently from the editor and embeds", %{view: view} do
    refute has_element?(view, "#reader [phx-click^='block_view:']")
    view |> form("#reader-content-idea", answer: "<b>Robins</b>") |> render_submit()
    assert has_element?(view, "#reader-receipt", "Received for idea — <b>Robins</b>")
    refute has_element?(view, "#reader-receipt b")
    refute has_element?(view, "#draft-receipt", "Robins")
    view |> form("#draft-content-idea", answer: "Lilies") |> render_submit()
    assert has_element?(view, "#draft-receipt", "Lilies")
    assert has_element?(view, "#reader-receipt", "Robins")
    refute has_element?(view, "[data-block-view]", "Robins")
    refute has_element?(view, "[role=alert]")
  end

  test "untrusted response metadata cannot change blocks or choose a non-form target", %{
    view: view
  } do
    click(view, "Edit", "#draft")

    params = %{
      "scope" => "reader",
      "block_id" => "idea",
      "answer" => "forged",
      "editor_id" => "draft",
      "id" => "idea",
      "attrs" => %{"prompt" => "forged"}
    }

    for patch <- [
          %{"scope" => "unknown"},
          %{"block_id" => "days"},
          %{"block_id" => "gone"},
          %{"answer" => "  "},
          %{"answer" => %{}}
        ] do
      render_submit(view, "block_view_response", Map.merge(params, patch))
      refute has_element?(view, "main", "forged")
    end

    assert has_element?(view, "#reader-receipt", "Please check")
    assert has_element?(view, "#reader-content-idea label", "What should we draw next?")
    assert has_element?(view, "#draft [data-block-id=idea]")
    refute has_element?(view, "[role=alert]")
  end

  test "component targets and state survive reordering and remain independent", %{view: view} do
    click(view, "Cheer", "#reader")
    click(view, "Edit", "#draft")
    block_action(view, "draft", "duplicate", "applause")
    [_, _, _, _, copy] = ids(view, "#draft")
    click(view, "Cheer", "#reader-content-#{copy}")
    click(view, "Cheer", "#reader-content-#{copy}")
    block_action(view, "draft", "move", copy, %{direction: "up"})
    assert has_element?(view, "#reader-content-applause output", "1 cheers")
    assert has_element?(view, "#reader-content-#{copy} output", "2 cheers")
    assert has_element?(view, "#draft-content-applause output", "0 cheers")
    refute has_element?(view, "[role=alert]")
  end

  test "editors can choose only trusted keys and never nest visitor forms", %{view: view} do
    click(view, "Edit", "#draft")
    block_action(view, "draft", "select", "idea")
    refute has_element?(view, "#draft form[phx-submit=block_view_response]")
    assert has_element?(view, "#reader form[phx-submit=block_view_response]")
    block_action(view, "draft", "select", "applause")
    assert has_element?(view, "#draft-form-applause option[selected]", "Cheers")

    render_change(view, "block_view:update", %{
      "editor_id" => "draft",
      "id" => "applause",
      "attrs" => %{"component" => "Elixir.DemoWeb.InteractiveLive.Counter"}
    })

    assert has_element?(view, "[role=alert]", "Choose an available component")
    assert has_element?(view, "#reader-content-applause button", "Cheer")

    view |> form("#draft-form-applause", attrs: %{component: ""}) |> render_change()
    assert has_element?(view, "#reader-content-applause", "Unavailable component")
    view |> form("#draft-form-applause", attrs: %{component: "Cheers"}) |> render_change()
    assert has_element?(view, "#reader-content-applause button", "Cheer")
  end
end
