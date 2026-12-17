defmodule DemoWeb.PersistenceLiveTest do
  use DemoWeb.ConnCase, async: false
  import Phoenix.LiveViewTest
  import DemoWeb.EditorHelpers

  alias Demo.{Documents, Persistence}
  alias Demo.Persistence.Repo

  setup do
    id = BlockView.Document.new_id()
    Phoenix.PubSub.subscribe(Demo.PubSub, "page:" <> id)
    %{id: id, path: "/persistence?id=#{id}"}
  end

  test "typing coalesces into a durable autosave and emits host events", %{
    conn: conn,
    path: path,
    id: id
  } do
    {:ok, view, _} = live(conn, path)
    click(view, "Start writing")
    type_content(view, "Draft")
    type_content(view, "Finished")
    assert has_element?(view, "[role=status]", "Unsaved changes")
    assert_receive {:change, %{"blocks" => [%{"attrs" => %{"content" => "Finished"}}]} = doc, 0}
    assert_receive {:save, ^doc, 1}, 3000
    assert has_element?(view, "[role=status]", "Saved")
    assert {:ok, ^doc, 1} = Persistence.open(id)
    {:ok, reopened, _} = live(conn, path)
    assert has_element?(reopened, "[data-block-id]", "Finished")
    assert %{rows: [[bytes]]} = Repo.query!("SELECT document FROM pages WHERE slug = ?", [id])
    assert %{"schema_version" => 2, "document" => ^doc} = JSON.decode!(bytes)
  end

  test "simultaneous edits keep the stale draft exportable until explicit reload", %{
    conn: conn,
    path: path,
    id: id
  } do
    assert {:ok, 1} = Persistence.save(id, Documents.seed(), 0)
    {:ok, left, _} = live(conn, path)
    {:ok, right, _} = live(conn, path)

    for view <- [left, right] do
      click(view, "Edit")
      block_action(view, "main", "select", "a")
    end

    type_content(left, "Saved first")
    click(left, "Save now")
    type_content(right, "Local draft")
    click(right, "Save now")
    assert has_element?(right, "[role=alert]", "Autosave is paused")
    click(right, "Export draft")
    assert has_element?(right, "#export", "Local draft")
    render_click(right, "save")

    assert {:ok, %{"blocks" => [%{"attrs" => %{"content" => "Saved first"}}]}, 2} =
             Persistence.open(id)

    type_content(right, String.duplicate("x", 10_001))
    assert has_element?(right, "button[phx-click=copy_draft][disabled]")
    render_click(right, "copy_draft")
    assert has_element?(right, "[role=alert]", "Autosave is paused")
    type_content(right, "Local draft")
    refute has_element?(right, "button[phx-click=copy_draft][disabled]")
    click(right, "Discard draft and reload")
    assert has_element?(right, "[data-block-id]", "Saved first")
    refute has_element?(right, "[role=alert]")
  end

  test "concurrent first writes and updates have just one winner", %{id: id} do
    for revision <- [0, 1] do
      results =
        ["A#{revision}", "B#{revision}"]
        |> Task.async_stream(fn content ->
          doc = put_in(Documents.seed(), ["blocks", Access.at(0), "attrs", "content"], content)
          Persistence.save(id, doc, revision)
        end)
        |> Enum.to_list()

      assert {:ok, {:ok, revision + 1}} in results
      assert {:ok, {:error, :stale}} in results
    end
  end

  test "invalid imports preserve the draft and revision, valid legacy imports migrate safely", %{
    conn: conn,
    path: path,
    id: id
  } do
    {:ok, 1} = Persistence.save(id, Documents.seed(), 0)
    {:ok, view, _} = live(conn, path)

    for bytes <- ["{", ~s({"version":1,"blocks":[{}]}), ~s({"schema_version":3,"document":{}})] do
      view |> form("#import", json: bytes) |> render_submit()
      assert has_element?(view, "[role=alert]", "Import failed")
      assert has_element?(view, "[data-block-id]", "Hello")
    end

    refute_received {:change, _, _}
    assert {:ok, _, 1} = Persistence.open(id)

    legacy =
      ~s({"version":1,"blocks":[{"id":"a","type":"text","attrs":{"body":"<script>alert</script>"}}]})

    view |> form("#import", json: legacy) |> render_submit()
    assert has_element?(view, "[data-block-id]", "<script>alert</script>")
    refute has_element?(view, "#sheet-main script")
    click(view, "Save now")
    assert {:ok, _, 2} = Persistence.open(id)
  end

  test "read only sessions cannot forge an import or save", %{conn: conn, path: path, id: id} do
    {:ok, view, _} = live(init_test_session(conn, %{"can_edit" => false}), path)
    refute has_element?(view, "#save")
    render_click(view, "import", %{"json" => JSON.encode!(Documents.seed())})
    render_click(view, "save")
    assert {:ok, %{"blocks" => []}, 0} = Persistence.open(id)
    refute_received {:change, _, _}
  end

  test "temporary upload paths cannot enter saved media or imported drafts", %{
    conn: conn,
    id: id,
    path: path
  } do
    {:ok, view, _} = live(conn, path)
    url = "/uploads/files/temporary"

    for {type, patch} <- [
          {"audio", %{"url" => url}},
          {"video", %{"captions" => url}},
          {"file", %{"url" => url}},
          {"gallery", %{"items" => [%{"url" => url, "alt" => ""}]}}
        ] do
      attrs = Map.merge(BlockView.Collections.Media.blocks()[type].defaults(), patch)
      doc = %{"version" => 1, "blocks" => [%{"id" => "media", "type" => type, "attrs" => attrs}]}
      assert {:error, :invalid} = Persistence.save(id, doc, 0)
      view |> form("#import", json: JSON.encode!(doc)) |> render_submit()
      assert has_element?(view, "[role=alert]", "Import failed")
    end

    assert {:ok, %{"blocks" => []}, 0} = Persistence.open(id)
  end

  test "bad stored data cannot be silently overwritten", %{conn: conn, path: path, id: id} do
    Repo.query!("INSERT INTO pages(slug, document) VALUES (?, ?)", [id, "{}"])
    {:ok, view, _} = live(conn, path)
    assert has_element?(view, "[role=alert]", "Unable to open")
    refute has_element?(view, "#save")
  end

  test "a stale draft above the export limit can be saved as a new page", %{
    conn: conn,
    path: path,
    id: id
  } do
    text = String.duplicate("a", 9900)

    blocks =
      for i <- 1..106, do: %{"type" => "text", "id" => "b#{i}", "attrs" => %{"content" => text}}

    doc = %{"version" => 1, "blocks" => blocks}
    assert {:ok, 1} = Persistence.save(id, doc, 0)
    {:ok, view, _} = live(conn, path)
    assert {:ok, 2} = Persistence.save(id, Documents.seed(), 1)
    click(view, "Edit")
    render_hook(view, "block_view:duplicate", %{"editor_id" => "main", "id" => "b1"})
    click(view, "Save now")
    click(view, "Export draft")
    assert has_element?(view, "[role=alert]", "Cannot export")
    click(view, "Save my copy")
    {url, _} = assert_redirect(view)
    assert "/persistence?id=" <> copy_id = url
    assert {:ok, copy, 1} = Persistence.open(copy_id)
    assert length(copy["blocks"]) == 107
    assert {:ok, original, 2} = Persistence.open(id)
    assert original == Documents.seed()
  end
end
