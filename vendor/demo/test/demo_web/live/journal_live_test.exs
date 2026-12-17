defmodule DemoWeb.JournalLiveTest do
  use DemoWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  alias Demo.{Journal, Store}

  test "the fixture and blank template survive JSON validation" do
    registry = Demo.Catalog.journal_registry()

    for doc <- [Journal.document(), Journal.blank()] do
      assert {:ok, ^doc} =
               doc |> JSON.encode!() |> JSON.decode!() |> BlockView.Codec.load(registry)
    end
  end

  test "the header switches between viewing and editing", %{conn: conn} do
    {:ok, view, _} = live(conn, "/journal/" <> Journal.new_id())
    toggle = ".journal-bar #journal-toggle"

    assert has_element?(view, toggle, "View")
    assert has_element?(view, toggle <> " svg")
    refute has_element?(view, ".journal-page #journal-toggle")
    render_click(element(view, toggle))
    assert has_element?(view, toggle, "Edit")
    assert has_element?(view, toggle <> " svg")
    refute has_element?(view, ".journal-page #journal-toggle")
    render_click(element(view, toggle))
    assert has_element?(view, ".journal-page .bv-toolbar")
  end

  test "each new journal gets a separate URL", %{conn: conn} do
    first = redirected_to(get(conn, "/journal"))
    assert first =~ ~r{^/journal/[\w-]+$}
    refute first == redirected_to(get(conn, "/journal"))
  end

  test "a stale edit can be recovered in a copy without clobbering the saved version", %{
    conn: conn
  } do
    id = Journal.new_id()
    path = "/journal/" <> id
    {:ok, first, _} = live(conn, path)
    {:ok, second, _} = live(conn, path)

    change_title(first, "The north coast")
    change_title(second, "The southern shore")
    render_hook(first, "save")
    render_hook(second, "save")
    assert has_element?(second, "[role=alert]", "A newer version")
    assert Store.get({:journal, id}) =~ "The north coast"

    render_hook(second, "block_view:undo", %{"editor_id" => "journal"})
    assert has_element?(second, "[role=alert]", "A newer version")
    render_hook(second, "block_view:redo", %{"editor_id" => "journal"})
    second |> element("button", "Save my copy") |> render_click()
    {copy_path, _} = assert_redirect(second)
    refute copy_path == path
    {:ok, copy, _} = live(conn, copy_path)
    assert has_element?(copy, "h1", "The southern shore")
  end

  test "invalid input blocks saves and navigation until corrected to the accepted value", %{
    conn: conn
  } do
    id = Journal.new_id()
    {:ok, view, _} = live(conn, "/journal/" <> id)
    change_title(view, "New title")
    target = %{"editor_id" => "journal", "id" => "byline"}
    render_hook(view, "block_view:select", target)

    change_name = fn name ->
      render_hook(view, "block_view:update", Map.put(target, "attrs", %{"name" => name}))
    end

    change_name.("")

    for action <- ~w(save preview new copy_draft) do
      render_hook(view, action)
      assert has_element?(view, ".journal-status", "Fix errors")
      refute Store.get({:journal, id})
    end

    change_name.("Elin Moss")
    assert has_element?(view, ".journal-status", "Saving")
    assert_eventually_saved(id, 60)
    assert Store.get({:journal, id}) =~ "New title"
    assert has_element?(view, ".journal-status", "Saved")
  end

  defp assert_eventually_saved(_, 0), do: flunk("autosave did not resume")

  defp assert_eventually_saved(id, attempts) do
    unless Store.get({:journal, id}) do
      Process.sleep(25)
      assert_eventually_saved(id, attempts - 1)
    end
  end

  test "read-only sessions cannot mutate or save", %{conn: conn} do
    id = Journal.new_id()
    {:ok, view, _} = live(init_test_session(conn, %{"can_edit" => false}), "/journal/" <> id)
    render_hook(view, "preview")
    change_title(view, "Injected")
    render_hook(view, "save")
    assert has_element?(view, "#journal-preview h1", "Walking above the sea")
    refute has_element?(view, "[data-bv-grip]")
    refute Store.get({:journal, id})
  end

  defp change_title(view, title) do
    target = %{"id" => "heading", "editor_id" => "journal"}
    render_hook(view, "block_view:select", target)
    render_hook(view, "block_view:update", Map.put(target, "attrs", %{"content" => title}))
  end

  test "undo before the first save restores the blank draft", %{conn: conn} do
    {:ok, view, _} = live(conn, "/journal/" <> Journal.new_id() <> "?blank=1")
    change_title(view, "Temporary")
    render_hook(view, "block_view:undo", %{"editor_id" => "journal"})
    assert has_element?(view, ".journal-status", "Draft")
  end
end
