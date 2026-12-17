defmodule DemoWeb.ThemesLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  @path "/playground/themes"
  @keys ~w(open editorial docs marketing minimal app headless)
  @draft "theme-draft"

  test "one editable sample feeds seven labeled readers", %{conn: conn} do
    {:ok, view, html} = live(conn, @path)
    assert has_element?(view, "#theme-draft[data-editing=true]")
    assert has_element?(view, "[data-bv-local-image='/images/kalsoy.png'] #theme-draft")
    assert has_element?(view, "#reader-app [data-publication-figure]", "Figure")
    refute has_element?(view, "#theme-draft [data-publication-figure]")
    assert_readers(view, "heading", "Walking above the sea")
    assert_readers(view, "nested", "cloud lifted")
    doc = LazyHTML.from_document(html)
    ids = doc |> LazyHTML.query("[id]") |> LazyHTML.attribute("id")
    assert ids == Enum.uniq(ids)

    for key <- @keys do
      assert has_element?(view, "#panel-#{key} > h2")

      tabs =
        LazyHTML.query(doc, "#reader-#{key} [role=tab]") |> LazyHTML.attribute("aria-controls")

      assert length(tabs) == 2
      for id <- tabs, do: assert(has_element?(view, "#reader-#{key} ##{id}[role=tabpanel]"))
    end
  end

  test "only accepted draft edits and undo change the readers", %{conn: conn} do
    {:ok, view, _} = live(conn, @path)
    block_action(view, @draft, "select", "text")
    update_text(view, @draft, "Updated")
    assert_readers(view, "text", "Updated")
    update_text(view, @draft, [%{"text" => "Rejected", "marks" => ["unknown"]}])
    assert has_element?(view, "#theme-draft [role=alert]")
    for scope <- ["reader-app", "other"], do: update_text(view, scope, "Forged")
    assert_readers(view, "text", "Updated")
    click(view, "Undo", "#bv-tools-theme-draft-history")
    assert_readers(view, "text", "By the time the ferry")
    refute has_element?(view, "#theme-draft [role=alert]")
  end

  test "read-only sessions can answer but cannot enter edit mode or update text", %{conn: conn} do
    {:ok, view, _} = live(init_test_session(conn, %{"can_edit" => false}), @path)
    render_hook(view, "block_view:toggle", %{editor_id: @draft})
    block_action(view, @draft, "select", "text")
    update_text(view, @draft, "Injected")
    refute has_element?(view, "#theme-draft-toggle")
    refute has_element?(view, "#bv-tools-theme-draft-history")
    assert_readers(view, "text", "By the time the ferry")
    view |> form("#reader-headless-content-ask", answer: "More walks") |> render_submit()
    assert has_element?(view, "#reader-headless-receipt", "Response received")
  end

  test "receipts belong to the submitting scope and visible form", %{conn: conn} do
    {:ok, view, _} = live(conn, @path)
    params = %{"scope" => @draft, "block_id" => "ask", "answer" => "Walks"}
    render_submit(view, "block_view_response", %{params | "scope" => "forged"})
    refute has_element?(view, "main", "Response received")
    block_action(view, @draft, "select", "ask")
    refute has_element?(view, "form#theme-draft-content-ask")
    render_submit(view, "block_view_response", params)
    refute has_element?(view, "#theme-draft-receipt", "Response received")

    view |> form("#reader-open-content-ask", answer: "Walks") |> render_submit()
    assert has_element?(view, "#reader-open-receipt", "Response received")
    refute has_element?(view, "#reader-app-receipt", "Response received")
    assert has_element?(view, "#theme-draft [data-block-id=ask][data-selected=true]")

    block_action(view, @draft, "select", "text")
    view |> form("#theme-draft-content-ask", answer: "Other trails") |> render_submit()
    assert has_element?(view, "#theme-draft-receipt", "Response received")
    refute has_element?(view, "#reader-open-receipt", "Response received")

    render_submit(view, "block_view_response", %{
      params
      | "scope" => "reader-app",
        "block_id" => "tabs"
    })

    assert has_element?(view, "#reader-app-receipt", "Please check")
    assert_readers(view, "text", "By the time the ferry")
  end

  test "component state survives edits and stays local", %{conn: conn} do
    {:ok, view, _} = live(conn, @path)
    click(view, "Cheer", "#reader-app")
    block_action(view, @draft, "select", "text")
    update_text(view, @draft, "New title")
    assert has_element?(view, "#reader-app-content-applause output", "1 cheers")
    assert has_element?(view, "#reader-open-content-applause output", "0 cheers")
    assert has_element?(view, "#theme-draft-content-applause output", "0 cheers")
  end

  defp update_text(view, scope, content) do
    block_action(view, scope, "update", "text", %{attrs: %{"content" => content}})
  end

  defp assert_readers(view, id, content) do
    for key <- @keys do
      assert has_element?(view, "#reader-#{key}-content-#{id}", content)
    end
  end
end
