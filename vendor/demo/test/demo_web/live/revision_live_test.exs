defmodule DemoWeb.RevisionLiveTest do
  use DemoWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  alias BlockView.{Editor, Storage.Session}
  alias Demo.{Catalog, Documents, Persistence}
  alias Demo.Persistence.{History, Repo}

  setup do
    slug = BlockView.Document.new_id()
    Phoenix.PubSub.subscribe(Demo.PubSub, "page:" <> slug)
    %{slug: slug, path: "/persistence?id=#{slug}"}
  end

  test "restore cancels old saves and rejects stale confirmation", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    north = document("North")
    assert {:ok, 1} = Persistence.save(slug, north, 0)
    {:ok, view, _} = live(conn, path)
    edit(view, "South")
    click(view, "Save now")
    assert_receive {:save, _, 2}
    click(view, "Export draft")
    assert has_element?(view, "#export", "South")
    revision(view, "Preview version 1")
    assert has_element?(view, "#history-1", "North")
    revision(view, "Restore version 1")
    assert_receive {:save, ^north, 3}
    refute has_element?(view, "#history-1")
    refute has_element?(view, "#export")
    click(view, "Edit")
    assert has_element?(view, "button[phx-click='block_view:undo'][disabled]")
    refute has_element?(view, "#bv-tools-main-history[data-active-id]")
    send(view.pid, {:timeout, make_ref(), :block_view_save})
    render_click(view, "publish", %{"revision" => "2", "number" => "2"})
    render_click(view, "restore_version", %{"revision" => "2", "number" => "1"})
    assert has_element?(view, "#version-3", "Current draft")
    assert {:ok, ^north, 3} = Persistence.open(slug)
    assert {:error, :not_found} = History.published(slug)
    refute_received {:save, _, _}
  end

  test "a cancelled reference cannot run the writer even when the session is dirty" do
    editor = Editor.new("main", Documents.seed(), Catalog.writing_registry())
    session = Session.new(editor, 1)
    assert {:ok, pending} = Session.import_json(session, JSON.encode!(document("Soon")))
    assert is_reference(pending.timer)
    cancelled = Session.cancel(pending)
    assert Session.dirty?(cancelled)

    assert cancelled ==
             Session.timeout(cancelled, pending.timer, fn _, _ ->
               flunk("cancelled writer ran")
             end)
  end

  test "an intentional first save can publish an empty document", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    {:ok, view, _} = live(conn, path)
    refute has_element?(view, "#publish")
    click(view, "Save now")
    assert_receive {:save, %{"blocks" => []}, 1}
    revision(view, "Publish version 1")
    assert {:ok, %{"blocks" => []}, 1} = History.published(slug)
  end

  test "timed saves preserve the old preview, publishing preserves selection and undo", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    north = document("North")
    south = document("South")
    {:ok, 1} = Persistence.save(slug, north, 0)
    {:ok, view, _} = live(conn, path)
    revision(view, "Publish version 1")
    revision(view, "Preview version 1")
    edit(view, "South")
    assert_receive {:save, ^south, 3}, 3000
    assert has_element?(view, "#history-1", "North")
    assert {:ok, ^north, 1} = History.published(slug)
    revision(view, "Publish version 2")
    assert {:ok, ^south, 2} = History.published(slug)
    revision(view, "Unpublish")
    assert {:error, :not_found} = History.published(slug)
    assert has_element?(view, "#bv-tools-main-history[data-active-id=a]")
    click(view, "Undo")
    click(view, "Save now")
    assert_receive {:save, ^north, 6}
    refute_received {:save, _, _}
  end

  test "dirty, invalid and mismatched commands cannot change a publication", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    north = document("North")
    south = document("South")
    {:ok, 1} = Persistence.save(slug, north, 0)
    {:ok, view, _} = live(conn, path)
    revision(view, "Publish version 1")
    click(view, "Turn off autosave")
    view |> form("#import", json: JSON.encode!(south)) |> render_submit()
    click(view, "Save now")
    assert {:ok, ^south, 2} = History.fetch(slug, 2)

    for {lock, number} <- [{"3", "1"}, {"3", "+2"}, {"3", "02"}, {"3x", "2"}, {"2", "2"}] do
      render_click(view, "publish", %{"revision" => lock, "number" => number})
    end

    edit(view, String.duplicate("x", 10_001))
    assert has_element?(view, ".masthead", "Fix errors")
    blocked(view)
    type_content(view, "Pending")
    assert has_element?(view, ".masthead", "Unsaved changes")
    blocked(view)
    assert {:ok, ^north, 1} = History.published(slug)
    assert {:ok, ^south, 3} = Persistence.open(slug)
  end

  test "read-only sessions load only the published snapshot and cannot invoke editor events", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    readonly = init_test_session(conn, %{"can_edit" => false, "can_publish" => true})
    {:ok, 1} = Persistence.save(slug, document("North"), 0)
    {:ok, _, html} = live(readonly, path)
    refute html =~ "North"
    {:ok, author, _} = live(conn, path)
    revision(author, "Publish version 1")
    {:ok, 3} = Persistence.save(slug, document("Private"), 2)
    {:ok, view, html} = live(readonly, path)
    assert html =~ "North"
    refute html =~ "Private"
    refute has_element?(view, "#revision-panel")

    for event <- ~w(preview_version restore_version publish unpublish older_versions export) do
      render_click(view, event, %{"revision" => "3", "number" => "2"})
    end

    refute render(view) =~ "Private"
    assert {:ok, _, 3} = Persistence.open(slug)
  end

  test "edit-only users can restore but cannot publish or unpublish", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    {:ok, 1} = Persistence.save(slug, document("North"), 0)
    {:ok, author, _} = live(conn, path)
    revision(author, "Publish version 1")
    {:ok, 3} = Persistence.save(slug, document("South"), 2)
    {:ok, view, _} = live(init_test_session(conn, %{"can_publish" => false}), path)
    refute has_element?(view, "#publish")
    refute has_element?(view, "#unpublish")
    render_click(view, "publish", %{"revision" => "3", "number" => "2"})
    render_click(view, "unpublish", %{"revision" => "3"})
    revision(view, "Restore version 1")
    assert has_element?(view, "#version-3", "Current draft")
    assert has_element?(view, "#version-1", "Published")
    assert {:ok, _, 4} = Persistence.open(slug)
  end

  test "a conflicting publication keeps an exportable private copy and reload clears preview", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    north = document("North")
    {:ok, 1} = Persistence.save(slug, north, 0)
    {:ok, author, _} = live(conn, path)
    {:ok, stale, _} = live(conn, path)
    {:ok, copy, _} = live(conn, path)
    revision(stale, "Preview version 1")
    revision(author, "Publish version 1")

    for view <- [stale, copy] do
      revision(view, "Publish version 1")
      assert has_element?(view, "[role=alert]", "Autosave is paused")
      assert has_element?(view, "#publish[disabled]")
    end

    click(stale, "Discard draft and reload")
    refute has_element?(stale, "#history-1")
    assert has_element?(stale, "#version-1", "Published")
    edit(copy, "Local")
    click(copy, "Export draft")
    assert has_element?(copy, "#export", "Local")
    click(copy, "Save my copy")
    {"/persistence?id=" <> other, _} = assert_redirect(copy)
    assert {:ok, _, 1} = Persistence.open(other)
    assert {:error, :not_found} = History.published(other)
    assert {:ok, ^north, 1} = History.published(slug)
    assert {:ok, ^north, 2} = Persistence.open(slug)
  end

  test "unreadable history cannot replace a working draft", %{conn: conn, path: path, slug: slug} do
    south = document("South")
    {:ok, 1} = Persistence.save(slug, document("North"), 0)
    {:ok, 2} = Persistence.save(slug, south, 1)
    {:ok, view, _} = live(conn, path)
    Repo.query!("UPDATE page_revisions SET document = '{}' WHERE slug = ? AND number = 1", [slug])
    revision(view, "Preview version 1")
    refute has_element?(view, "#history-1")
    assert has_element?(view, "#revision-panel [aria-live]", "unavailable")
    revision(view, "Restore version 1")
    assert has_element?(view, "#revision-panel [aria-live]", "Could not")
    assert has_element?(view, "#main", "South")
    assert {:ok, ^south, 2} = Persistence.open(slug)
    refute_received {:save, _, _}
  end

  test "older versions use the server cursor and a preview cannot answer for the draft", %{
    conn: conn,
    path: path,
    slug: slug
  } do
    question = %{
      "version" => 1,
      "blocks" => [
        %{
          "type" => "form",
          "id" => "idea",
          "attrs" => BlockView.Collections.Interactive.Form.defaults()
        }
      ]
    }

    {:ok, 1} = Persistence.save(slug, question, 0)

    for n <- 2..20 do
      assert {:ok, ^n} = Persistence.save(slug, document(to_string(n)), n - 1)
    end

    {:ok, 21} = Persistence.save(slug, question, 20)
    {:ok, view, _} = live(conn, path)
    refute has_element?(view, "#version-1")
    render_click(view, "older_versions", %{"cursor" => "1"})
    revision(view, "Preview version 1")
    assert has_element?(view, "#history-1 form")
    refute has_element?(view, "#older-versions")

    render_submit(view, "block_view_response", %{
      "scope" => "history-1",
      "block_id" => "idea",
      "answer" => "Test"
    })

    refute render(view) =~ "Response received"
    view |> form("#main-content-idea", answer: "Test") |> render_submit()
    assert render(view) =~ "Response received"
    revision(view, "Restore version 1")
    refute render(view) =~ "Response received"
  end

  test "a preview on the second page stays visible after another save", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    for n <- 1..21 do
      assert {:ok, ^n} = Persistence.save(slug, document("Content #{n}"), n - 1)
    end

    {:ok, view, _} = live(conn, path)
    revision(view, "Load older versions")
    revision(view, "Preview version 1")
    edit(view, "Content 22")
    click(view, "Save now")
    assert has_element?(view, "#version-22", "Current draft")
    assert has_element?(view, "#history-1", "Content 1")
    refute has_element?(view, "#older-versions")
    revision(view, "Close preview")
    refute has_element?(view, "#history-1")
  end

  test "history retry preserves the local editor and the lock returned from saving", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    {:ok, 1} = Persistence.save(slug, document("North"), 0)
    {:ok, view, _} = live(conn, path)
    sql = "UPDATE page_revisions SET inserted_at = ? WHERE slug = ? AND number = 1"
    Repo.query!(sql, ["unreadable", slug])
    edit(view, "South")
    click(view, "Save now")
    assert has_element?(view, ".masthead", "Revision 2 · Saved")
    assert has_element?(view, "button[phx-click=retry_history]")
    Repo.query!(sql, ["2026-12-16 00:00:00.000000", slug])
    {:ok, 3} = Persistence.save(slug, document("Another writer"), 2)
    view |> element("button[phx-click=retry_history]") |> render_click()
    assert has_element?(view, "#version-2", "Current draft")
    refute has_element?(view, "#version-3")
    assert has_element?(view, "#bv-tools-main-history[data-active-id=a]")
    revision(view, "Publish version 2")
    assert has_element?(view, "[role=alert]", "Autosave is paused")
    assert {:error, :not_found} = History.published(slug)
  end

  test "restoring with autosave off keeps the setting until resumed", %{
    conn: conn,
    slug: slug,
    path: path
  } do
    {:ok, 1} = Persistence.save(slug, document("North"), 0)
    {:ok, 2} = Persistence.save(slug, document("South"), 1)
    {:ok, view, _} = live(conn, path)
    click(view, "Turn off autosave")
    revision(view, "Restore version 1")
    edit(view, "West")
    click(view, "Turn on autosave")
    west = document("West")
    assert_receive {:save, ^west, 4}, 3000
  end

  defp blocked(view) do
    for id <- ~w(publish unpublish restore-1), do: assert(has_element?(view, "##{id}[disabled]"))
    render_click(view, "publish", %{"revision" => "3", "number" => "2"})
    render_click(view, "unpublish", %{"revision" => "3"})
    render_click(view, "restore_version", %{"revision" => "3", "number" => "1"})
  end

  defp document(text),
    do: put_in(Documents.seed(), ["blocks", Access.at(0), "attrs", "content"], text)

  defp edit(view, text) do
    click(view, "Edit")
    block_action(view, "main", "select", "a")
    type_content(view, text)
  end

  defp revision(view, label), do: click(view, label, "#revision-panel")
end
