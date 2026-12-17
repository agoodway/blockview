defmodule DemoWeb.SpecimenTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest

  test "display, edit and reset preserve or replace the accepted specimen", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground/gallery?type=testimonial")
    view |> form(".pg-fields form:first-child", attrs: %{author: "Ola"}) |> render_change()
    view |> form(".pg-settings", attrs: %{alignment: "right"}) |> render_change()
    assert has_element?(view, "#result figure[data-alignment=right]", "Ola")
    json = document(view)
    click(view, "Display")
    assert has_element?(view, "[hidden][inert] > .pg-fields")
    assert has_element?(view, "#result figure[data-alignment=right]", "Ola")
    assert document(view) == json
    click(view, "Edit")
    assert has_element?(view, ".pg-fields input[value=Ola]")
    assert document(view) == json
    click(view, "Reset specimen")
    assert has_element?(view, "#result figure[data-alignment=left]", "Anonymous")
    render_patch(view, "/playground/gallery?type=column")

    assert [%{"type" => "columns", "slots" => %{"columns" => [%{"type" => "column"}]}}] =
             document(view)["blocks"]

    render_patch(view, "/playground/gallery?type=unknown")
    assert has_element?(view, "#result h2")
  end

  test "invalid edits leave display and JSON intact", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground/gallery?type=byline")
    json = document(view)
    view |> form(".pg-fields form:first-child", attrs: %{name: " "}) |> render_change()
    assert has_element?(view, "[role=alert]")
    click(view, "Display")
    assert has_element?(view, "#result strong", "Elin Moss")
    assert document(view) == json
    click(view, "Reset specimen")
    refute has_element?(view, "button[phx-click=try][disabled]")
  end

  test "changing credit keeps a missing name invalid until corrected", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground/gallery?type=byline")
    view |> form(".pg-fields form:first-child", attrs: %{name: ""}) |> render_change()
    view |> form(".pg-settings", attrs: %{role: "editor"}) |> render_change()
    assert has_element?(view, "button[phx-click=try][disabled]")
    render_click(view, "try")
    assert has_element?(view, "[role=alert]", "Enter a name")
    view |> form(".pg-fields form:first-child", attrs: %{name: "Ola"}) |> render_change()
    refute has_element?(view, "button[phx-click=try][disabled]")
    assert has_element?(view, "#result", "Editor")
  end

  test "gallery search combines metadata and leaves the selected preview alone", %{conn: conn} do
    {:ok, view, _} = live(conn, "/playground/gallery?type=testimonial")
    json = document(view)
    view |> form("#pg-filter", filter: "  title   CORE ") |> render_change()
    assert has_element?(view, ".pg-picker a", "Heading")
    assert has_element?(view, ".pg-picker a kbd", "#")
    refute has_element?(view, ".pg-picker a", "Testimonial")
    assert document(view) == json
  end

  defp click(view, label), do: view |> element(".pg-specimen button", label) |> render_click()

  defp document(view),
    do:
      view
      |> element("#document-json")
      |> render()
      |> LazyHTML.from_fragment()
      |> LazyHTML.text()
      |> Jason.decode!()
end
