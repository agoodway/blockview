defmodule DemoWeb.LayoutsLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  test "edit a nested page, change responsive settings, save and reload", %{conn: conn} do
    path = "/layouts/" <> BlockView.Document.new_id()
    {:ok, view, _} = live(conn, path)
    click(view, "Edit", "#page")
    block_action(view, "page", "select", "morning")
    type_content(view, "<strong>Low tide</strong>", "#page-row-morning")
    assert has_element?(view, "#preview-content-left", "<strong>Low tide</strong>")

    refute has_element?(
             view,
             "#preview strong, #preview button, #preview form, #preview [phx-hook]"
           )

    block_action(view, "page", "settings", "schedule")

    view
    |> form("#page-settings-schedule form", attrs: %{columns: "3", narrow: "2"})
    |> render_submit()

    assert has_element?(view, "#preview-content-schedule[data-columns='3'][data-narrow='2']")
    view |> element("#save") |> render_click()
    {:ok, fresh, _} = live(conn, path)
    assert has_element?(fresh, "#preview-content-left", "<strong>Low tide</strong>")
    assert has_element?(fresh, "#preview-content-schedule[data-columns='3'][data-narrow='2']")
  end

  test "Northbound supports selecting ancestors, validated resizing, moves and hook-free preview",
       %{conn: conn} do
    {:ok, view, html} = live(conn, "/layouts/landing")
    assert html =~ "Take the slower route."
    view |> element("#grip-walk") |> render_click()
    assert has_element?(view, ".bv-path [aria-current]", "Heading")
    view |> element(".bv-path button", "Columns") |> render_click()
    assert has_element?(view, "#page-content-islands-resize[aria-valuenow='50']")
    view |> form("#properties-islands", attrs: %{ratio: "65"}) |> render_submit()
    assert has_element?(view, "#page-content-islands[data-ratio='65']")

    render_hook(view, "block_view:update", %{
      editor_id: "page",
      id: "islands",
      attrs: %{ratio: "99"}
    })

    assert has_element?(view, "#page-content-islands[data-ratio='65']")
    assert has_element?(view, "[role=alert]", "ratio")
    view |> element("#grip-explore") |> render_click()
    view |> form("#move-explore", destination: "photo:content", position: 1) |> render_submit()
    assert has_element?(view, "#page-content-photo > .bv-list > #page-row-explore:first-child")
    assert has_element?(view, "[role=status]", "Moved to position 1")
    view |> element("#preview-open") |> render_click()

    for device <- ~w(phone tablet desktop) do
      view |> element("#preview-#{device}") |> render_click()

      assert has_element?(
               view,
               "[data-device=#{device}] #preview-content-islands[data-ratio='65']"
             )

      refute has_element?(view, "#page, #preview [phx-hook], #preview button, #preview form")
    end

    view |> element("#preview-exit") |> render_click()
    assert has_element?(view, "#page-row-explore[aria-current]")
  end
end
